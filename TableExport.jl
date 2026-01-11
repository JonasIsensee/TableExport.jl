"""
TableExport.jl - Flexible, config-driven Excel table export using LibXLSXWriter.jl

Creates professionally formatted Excel files from tabular data with full configuration support.
Column-specific formatting is controlled via TOML config files, not hardcoded in scripts.
"""
module TableExport

using LibXLSXWriter
using LibXLSXWriter: workbook_new, workbook_close, workbook_add_worksheet, workbook_add_format,
                     worksheet_write_string, worksheet_set_row, worksheet_set_column,
                     worksheet_autofilter, worksheet_freeze_panes,
                     format_set_bold, format_set_italic, format_set_font_size, format_set_font_color,
                     format_set_bg_color, format_set_border, format_set_align, format_set_rotation,
                     format_set_text_wrap,
                     LXW_ALIGN_CENTER, LXW_ALIGN_VERTICAL_CENTER, LXW_ALIGN_VERTICAL_BOTTOM
using CSV
using Dates

export export_tables, generate_config, ExportConfig, SheetConfig, ColumnConfig, SheetData

# ============================================================================
# Configuration Structures
# ============================================================================

"""Configuration for a single column"""
Base.@kwdef mutable struct ColumnConfig
    # Detection - ONE of these must be set
    index::Union{Int, Nothing} = nothing           # Column index (1-based)
    header::Union{String, Nothing} = nothing       # Exact header match
    header_pattern::Union{Regex, Nothing} = nothing # Regex pattern for header

    # Display
    display_header::Union{String, Nothing} = nothing     # Shortened header name
    width::Union{Float64, Nothing} = nothing             # Column width
    rotate_header::Union{Bool, Nothing} = nothing        # Rotate header 90° (nothing = auto-detect)
    center_content::Union{Bool, Nothing} = nothing       # Center cell content (nothing = auto-detect)
    wrap_text::Bool = true                               # Wrap text in cells

    # Content-based formatting rules
    format_rules::Vector{Dict{Symbol, Any}} = Dict{Symbol, Any}[]
end

"""In-memory table data (headers + rows)"""
Base.@kwdef struct SheetData
    headers::Vector{String}
    rows::Vector{Vector{Any}}
end

"""Configuration for a single sheet"""
Base.@kwdef mutable struct SheetConfig
    name::String = "Sheet1"                          # Sheet name
    source::Union{String, AbstractMatrix, SheetData, AbstractVector{<:AbstractVector}, Nothing} = nothing # CSV path or in-memory data
    headers::Union{Vector{String}, Nothing} = nothing # Optional headers for in-memory sources

    # Title section
    title::Union{String, Nothing} = nothing
    subtitle::Union{String, Nothing} = nothing

    # Header formatting
    header_bg_color::UInt32 = 0x4472C4
    header_font_color::UInt32 = 0xFFFFFF
    header_font_size::Int = 11
    header_height::Float64 = 80.0

    # Data formatting
    data_font_size::Int = 10
    alternate_rows::Bool = true
    alt_row_color::UInt32 = 0xE9EFF7

    # Layout
    freeze_header::Bool = true
    autofilter::Bool = true

    # Column configurations
    columns::Vector{ColumnConfig} = ColumnConfig[]

    # Auto-detection
    auto_detect_booleans::Bool = true
    boolean_values::Vector{String} = ["Ja", "Nein", "Yes", "No", "True", "False", "1", "0"]
    auto_rotate_booleans::Bool = true
    auto_boolean_width::Float64 = 4.0

    # Auto-coloring for boolean values
    auto_color_booleans::Bool = true
    boolean_true_color::UInt32 = 0xC6EFCE   # Light green for true/yes/ja
    boolean_false_color::UInt32 = 0xFFC7CE  # Light red for false/no/nein
    boolean_true_values::Vector{String} = ["Ja", "Yes", "True", "1"]
    boolean_false_values::Vector{String} = ["Nein", "No", "False", "0"]

    # Default column sizing
    min_col_width::Float64 = 8.0
    max_col_width::Float64 = 50.0
    header_width_factor::Float64 = 1.15  # Multiplier for header width (accounts for larger font)
    header_padding::Float64 = 3.0        # Extra padding for headers to avoid wrapping
end

"""Top-level export configuration"""
Base.@kwdef mutable struct ExportConfig
    output_path::String
    sheets::Vector{SheetConfig} = SheetConfig[]
end

# ============================================================================
# Column Detection and Analysis
# ============================================================================

"""Detected properties of a column"""
struct DetectedColumnInfo
    header::String
    index::Int
    is_boolean::Bool
    max_length::Int
    has_multiline::Bool
    suggested_width::Float64
end

to_cell_value(val) = val === missing ? "" : string(val)

"""Generate default column headers (Column 1, Column 2, ... )"""
default_headers(count::Int) = ["Column $(i)" for i in 1:count]

"""Normalize a sheet's source into headers and string data rows"""
function prepare_sheet_data(sheet_config::SheetConfig)
    source = sheet_config.source
    headers_override = sheet_config.headers

    # CSV source (existing behavior)
    if isa(source, String)
        csv_data = CSV.File(source; stringtype=String)
        headers = String.(propertynames(csv_data))
        data = [String[string(ismissing(row[col]) ? "" : row[col])
                      for col in propertynames(csv_data)]
                for row in csv_data]
        return headers, data
    end

    # SheetData wrapper (headers + rows provided together)
    if isa(source, SheetData)
        if headers_override !== nothing
            throw(ArgumentError("Do not supply headers in SheetConfig when using SheetData; use SheetData.headers instead."))
        end
        headers = copy(source.headers)
        col_count = length(headers)
        data = Vector{Vector{String}}()
        for row in source.rows
            if length(row) != col_count
                throw(ArgumentError("Row length $(length(row)) does not match headers length $(col_count)"))
            end
            push!(data, [to_cell_value(v) for v in row])
        end
        return headers, data
    end

    # Matrix source
    if source isa AbstractMatrix
        col_count = size(source, 2)
        headers = headers_override === nothing ? default_headers(col_count) : headers_override
        if length(headers) != col_count
            throw(ArgumentError("headers length $(length(headers)) does not match matrix column count $(col_count)"))
        end
        data = [ [to_cell_value(source[i, j]) for j in 1:col_count] for i in 1:size(source, 1) ]
        return headers, data
    end

    # Vector-of-vectors (ragged allowed, will be padded with "")
    if source isa AbstractVector{<:AbstractVector}
        col_count = headers_override === nothing ? (isempty(source) ? 0 : maximum(length.(source))) : length(headers_override)
        headers = headers_override === nothing ? default_headers(col_count) : headers_override

        if any(length(row) > col_count for row in source)
            throw(ArgumentError("A row has more elements than the provided headers"))
        end

        data = [ [to_cell_value(j <= length(row) ? row[j] : "") for j in 1:col_count] for row in source ]
        return headers, data
    end

    throw(ArgumentError("Unsupported sheet source type: $(typeof(source))"))
end

"""Analyze a column to detect its properties"""
function analyze_column(header::String, col_idx::Int, data::Vector{Vector{String}},
                       sheet_config::SheetConfig)::DetectedColumnInfo

    values = [row[col_idx] for row in data if col_idx <= length(row)]
    non_empty = filter(!isempty, strip.(values))

    # Detect if boolean column
    bool_values_lower = lowercase.(sheet_config.boolean_values)
    is_boolean = (sheet_config.auto_detect_booleans &&
                  !isempty(non_empty) &&
                  all(v -> lowercase(v) in bool_values_lower, non_empty))

    # Analyze content
    has_multiline = any(v -> '\n' in v, values)
    max_content_len = isempty(values) ? 0 : maximum(length.(values))
    header_len = length(header)

    # Calculate suggested width
    if is_boolean && sheet_config.auto_rotate_booleans
        suggested_width = sheet_config.auto_boolean_width
    else
        # Account for header font being larger than data font
        # and add padding to avoid text wrap in headers
        header_width = header_len * sheet_config.header_width_factor + sheet_config.header_padding
        content_width = max_content_len + 2
        suggested_width = max(header_width, content_width)
        suggested_width = clamp(suggested_width,
                               sheet_config.min_col_width,
                               sheet_config.max_col_width)
    end

    DetectedColumnInfo(header, col_idx, is_boolean, max_content_len,
                      has_multiline, Float64(suggested_width))
end

"""Find matching ColumnConfig for a given column"""
function find_column_config(header::String, col_idx::Int,
                           configs::Vector{ColumnConfig})::Union{ColumnConfig, Nothing}
    for config in configs
        # Check index match
        if !isnothing(config.index) && config.index == col_idx
            return config
        end
        # Check exact header match
        if !isnothing(config.header) && config.header == header
            return config
        end
        # Check pattern match
        if !isnothing(config.header_pattern) && occursin(config.header_pattern, header)
            return config
        end
    end
    nothing
end

# ============================================================================
# Format Creation
# ============================================================================

"""Create all standard formats for a workbook"""
function create_standard_formats(workbook, sheet_config::SheetConfig)::Dict{Symbol, Ptr{LibXLSXWriter.lxw_format}}
    formats = Dict{Symbol, Ptr{LibXLSXWriter.lxw_format}}()

    # Title format
    fmt = workbook_add_format(workbook)
    format_set_bold(fmt)
    format_set_font_size(fmt, 18)
    format_set_font_color(fmt, 0x1F4E79)
    formats[:title] = fmt

    # Subtitle format
    fmt = workbook_add_format(workbook)
    format_set_italic(fmt)
    format_set_font_size(fmt, 11)
    format_set_font_color(fmt, 0x666666)
    formats[:subtitle] = fmt

    # Header format (normal)
    fmt = workbook_add_format(workbook)
    format_set_bold(fmt)
    format_set_font_size(fmt, sheet_config.header_font_size)
    format_set_font_color(fmt, sheet_config.header_font_color)
    format_set_bg_color(fmt, sheet_config.header_bg_color)
    format_set_border(fmt, 1)
    format_set_align(fmt, LXW_ALIGN_CENTER)
    format_set_align(fmt, LXW_ALIGN_VERTICAL_CENTER)
    format_set_text_wrap(fmt)
    formats[:header] = fmt

    # Header format (rotated)
    fmt = workbook_add_format(workbook)
    format_set_bold(fmt)
    format_set_font_size(fmt, sheet_config.header_font_size)
    format_set_font_color(fmt, sheet_config.header_font_color)
    format_set_bg_color(fmt, sheet_config.header_bg_color)
    format_set_border(fmt, 1)
    format_set_align(fmt, LXW_ALIGN_CENTER)
    format_set_align(fmt, LXW_ALIGN_VERTICAL_BOTTOM)
    format_set_rotation(fmt, 90)
    format_set_text_wrap(fmt)
    formats[:header_rotated] = fmt

    # Data formats (normal and alternating)
    for (suffix, bg_color) in [(:data, nothing), (:data_alt, sheet_config.alt_row_color)]
        for centered in [false, true]
            fmt = workbook_add_format(workbook)
            format_set_font_size(fmt, sheet_config.data_font_size)
            format_set_border(fmt, 1)
            format_set_align(fmt, LXW_ALIGN_VERTICAL_CENTER)

            if centered
                format_set_align(fmt, LXW_ALIGN_CENTER)
            else
                format_set_text_wrap(fmt)
            end

            if !isnothing(bg_color)
                format_set_bg_color(fmt, bg_color)
            end

            key = centered ? Symbol(suffix, :_center) : suffix
            formats[key] = fmt
        end
    end

    formats
end

"""Create a custom format for content-based rules"""
function create_custom_format(workbook, sheet_config::SheetConfig,
                             bg_color::Union{UInt32, Nothing},
                             centered::Bool)::Ptr{LibXLSXWriter.lxw_format}
    fmt = workbook_add_format(workbook)
    format_set_font_size(fmt, sheet_config.data_font_size)
    format_set_border(fmt, 1)
    format_set_align(fmt, LXW_ALIGN_VERTICAL_CENTER)

    if centered
        format_set_align(fmt, LXW_ALIGN_CENTER)
    else
        format_set_text_wrap(fmt)
    end

    if !isnothing(bg_color)
        format_set_bg_color(fmt, bg_color)
    end

    fmt
end

# ============================================================================
# Content-Based Formatting Rules
# ============================================================================

"""Apply format rules to find matching background color"""
function apply_format_rules(value::String, rules::Vector{Dict{Symbol, Any}})::Union{UInt32, Nothing}
    value_lower = lowercase(strip(value))

    for rule in rules
        matched = false

        # Check exact match
        if haskey(rule, :value)
            if lowercase(string(rule[:value])) == value_lower
                matched = true
            end
        end

        # Check values list
        if haskey(rule, :values)
            if value_lower in lowercase.(string.(rule[:values]))
                matched = true
            end
        end

        # Check contains
        if haskey(rule, :contains)
            if occursin(lowercase(rule[:contains]), value_lower)
                matched = true
            end
        end

        # Check pattern
        if haskey(rule, :pattern)
            if occursin(rule[:pattern], value)
                matched = true
            end
        end

        if matched && haskey(rule, :bg_color)
            return rule[:bg_color]
        end
    end

    nothing
end

"""Apply automatic coloring for boolean values"""
function apply_boolean_auto_color(value::String, sheet_config::SheetConfig)::Union{UInt32, Nothing}
    value_lower = lowercase(strip(value))

    # Check if value is a "true" value
    true_values_lower = lowercase.(sheet_config.boolean_true_values)
    if value_lower in true_values_lower
        return sheet_config.boolean_true_color
    end

    # Check if value is a "false" value
    false_values_lower = lowercase.(sheet_config.boolean_false_values)
    if value_lower in false_values_lower
        return sheet_config.boolean_false_color
    end

    # No color for empty or unrecognized values
    nothing
end

# ============================================================================
# Sheet Name Validation
# ============================================================================

"""
Sanitize and validate Excel worksheet name.

Excel requirements:
- Max 31 characters
- Cannot contain: [ ] : * ? / \\
- Cannot be empty
"""
function sanitize_sheet_name(name::String)::String
    # Remove invalid characters
    sanitized = replace(name, r"[\[\]:*?/\\]" => "_")

    # Truncate to 31 characters
    if length(sanitized) > 31
        sanitized = sanitized[1:31]
        @warn "Sheet name '$(name)' truncated to 31 characters: '$(sanitized)'"
    end

    # Ensure not empty
    if isempty(sanitized)
        sanitized = "Sheet"
    end

    sanitized
end

# ============================================================================
# Sheet Export
# ============================================================================

"""Export a single sheet to the workbook"""
function export_sheet!(workbook, sheet_config::SheetConfig)
    # Load data
    isnothing(sheet_config.source) && error("Sheet source must be specified")

    headers, data = prepare_sheet_data(sheet_config)

    # Analyze columns
    detected_cols = Dict{Int, DetectedColumnInfo}()
    for (col_idx, header) in enumerate(headers)
        detected_cols[col_idx] = analyze_column(header, col_idx, data, sheet_config)
    end

    # Create worksheet with sanitized name
    sanitized_name = sanitize_sheet_name(sheet_config.name)
    worksheet = workbook_add_worksheet(workbook, sanitized_name)

    # Create formats
    formats = create_standard_formats(workbook, sheet_config)
    format_cache = Dict{Tuple{Union{UInt32, Nothing}, Bool}, Ptr{LibXLSXWriter.lxw_format}}()

    current_row = 0

    # Write title
    if !isnothing(sheet_config.title)
        title = replace(sheet_config.title, "{date}" => Dates.format(now(), "yyyy-mm-dd HH:MM:SS"))
        worksheet_write_string(worksheet, current_row, 0, title, formats[:title])
        current_row += 1
    end

    # Write subtitle
    if !isnothing(sheet_config.subtitle)
        subtitle = replace(sheet_config.subtitle, "{date}" => Dates.format(now(), "yyyy-mm-dd HH:MM:SS"))
        worksheet_write_string(worksheet, current_row, 0, subtitle, formats[:subtitle])
        current_row += 1
    end

    # Add spacing
    if !isnothing(sheet_config.title) || !isnothing(sheet_config.subtitle)
        current_row += 1
    end

    # Write header row
    header_row = current_row
    worksheet_set_row(worksheet, header_row, sheet_config.header_height, C_NULL)

    for (col_idx, header) in enumerate(headers)
        detected = detected_cols[col_idx]
        col_config = find_column_config(header, col_idx, sheet_config.columns)

        # Determine header text
        display_header = if !isnothing(col_config) && !isnothing(col_config.display_header)
            col_config.display_header
        else
            header
        end

        # Determine if rotated
        # Priority: explicit config > auto-detection
        rotate = if !isnothing(col_config) && !isnothing(col_config.rotate_header)
            col_config.rotate_header
        else
            detected.is_boolean && sheet_config.auto_rotate_booleans
        end

        fmt = rotate ? formats[:header_rotated] : formats[:header]
        worksheet_write_string(worksheet, header_row, col_idx - 1, display_header, fmt)
    end

    current_row += 1

    # Write data rows
    for (row_idx, row_data) in enumerate(data)
        excel_row = current_row + row_idx - 1
        is_alt = sheet_config.alternate_rows && row_idx % 2 == 0

        for (col_idx, header) in enumerate(headers)
            value = col_idx <= length(row_data) ? row_data[col_idx] : ""
            detected = detected_cols[col_idx]
            col_config = find_column_config(header, col_idx, sheet_config.columns)

            # Determine if centered
            # Priority: explicit config > auto-detection
            centered = if !isnothing(col_config) && !isnothing(col_config.center_content)
                col_config.center_content
            else
                detected.is_boolean
            end

            # Get base format
            suffix = is_alt ? :_alt : Symbol("")
            fmt_key = centered ? Symbol(:data, suffix, :_center) : Symbol(:data, suffix)
            cell_fmt = formats[fmt_key]

            # Apply format rules (priority: explicit rules > auto-coloring > base format)
            bg_color = nothing

            # 1. Check for explicit format rules
            if !isnothing(col_config) && !isempty(col_config.format_rules)
                bg_color = apply_format_rules(value, col_config.format_rules)
            # 2. Apply auto-coloring for boolean columns if no explicit rules
            elseif detected.is_boolean && sheet_config.auto_color_booleans
                bg_color = apply_boolean_auto_color(value, sheet_config)
            end

            # Apply color if determined
            if !isnothing(bg_color)
                cache_key = (bg_color, centered)
                cell_fmt = get!(format_cache, cache_key) do
                    create_custom_format(workbook, sheet_config, bg_color, centered)
                end
            end

            worksheet_write_string(worksheet, excel_row, col_idx - 1, value, cell_fmt)
        end
    end

    # Set column widths
    for (col_idx, detected) in detected_cols
        col_config = find_column_config(detected.header, col_idx, sheet_config.columns)

        width = if !isnothing(col_config) && !isnothing(col_config.width)
            # 1. Explicit width configured - use it
            col_config.width
        elseif !isnothing(col_config) && !isnothing(col_config.display_header)
            # 2. Display header configured but no explicit width - recalculate based on display_header
            display_header_len = length(col_config.display_header)

            # Use same logic as analyze_column but with display_header length
            if detected.is_boolean && sheet_config.auto_rotate_booleans
                sheet_config.auto_boolean_width
            else
                header_width = display_header_len * sheet_config.header_width_factor + sheet_config.header_padding
                content_width = detected.max_length + 2
                suggested = max(header_width, content_width)
                clamp(suggested, sheet_config.min_col_width, sheet_config.max_col_width)
            end
        else
            # 3. No config or only other settings - use auto-detected width
            detected.suggested_width
        end

        worksheet_set_column(worksheet, col_idx - 1, col_idx - 1, width, C_NULL)
    end

    # Apply autofilter
    if sheet_config.autofilter && !isempty(data)
        last_row = current_row + length(data) - 1
        last_col = length(headers) - 1
        worksheet_autofilter(worksheet, header_row, 0, last_row, last_col)
    end

    # Freeze panes
    if sheet_config.freeze_header
        worksheet_freeze_panes(worksheet, header_row + 1, 0)
    end
end

# ============================================================================
# Main Export Function
# ============================================================================

"""
Export tables to Excel file according to configuration.

# Arguments
- `config::ExportConfig`: Export configuration with sheets and formatting rules

# Example
```julia
config = ExportConfig(
    output_path="output.xlsx",
    sheets=[
        SheetConfig(
            name="Data",
            source="data.csv",
            title="My Report"
        )
    ]
)
export_tables(config)
```
"""
function export_tables(config::ExportConfig)
    workbook = workbook_new(config.output_path)

    for sheet_config in config.sheets
        export_sheet!(workbook, sheet_config)
    end

    workbook_close(workbook)
    return config.output_path
end

# ============================================================================
# Config Generation
# ============================================================================

"""
Generate a default configuration by analyzing CSV file(s).

# Arguments
- `csv_paths::Vector{String}`: Paths to CSV files to analyze
- `output_path::String`: Path for output Excel file

Returns an ExportConfig that can be modified and saved to TOML.
"""
function generate_config(csv_paths::Vector{String}, output_path::String)::ExportConfig
    sheets = SheetConfig[]

    for csv_path in csv_paths
        # Determine sheet name from filename
        sheet_name = replace(basename(csv_path), r"\.csv$"i => "")
        sheet_name = replace(titlecase(sheet_name), "_" => " ")

        # Sanitize to meet Excel requirements (max 31 chars, no special chars)
        sheet_name = sanitize_sheet_name(sheet_name)

        push!(sheets, SheetConfig(
            name=sheet_name,
            source=csv_path,
            title=sheet_name,
            subtitle="Generated: {date}"
        ))
    end

    ExportConfig(output_path=output_path, sheets=sheets)
end

"""Generate config from a single CSV file"""
generate_config(csv_path::String, output_path::String) = generate_config([csv_path], output_path)

end # module
