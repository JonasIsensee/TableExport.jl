"""
ConfigIO.jl - TOML serialization for TableExport configurations

Provides functions to save and load ExportConfig to/from TOML files.

Usage:
    include("TableExport.jl")
    using .TableExport
    include("ConfigIO.jl")
"""

using TOML

# This file is meant to be included after TableExport.jl is loaded
# It adds TOML serialization functions to Main namespace

# ============================================================================
# Serialization: Julia structs → TOML Dict
# ============================================================================

"""Convert a ColumnConfig to a TOML-compatible dictionary"""
function column_config_to_dict(col::TableExport.ColumnConfig)::Dict{String, Any}
    d = Dict{String, Any}()

    # Detection
    !isnothing(col.index) && (d["index"] = col.index)
    !isnothing(col.header) && (d["header"] = col.header)
    !isnothing(col.header_pattern) && (d["header_pattern"] = col.header_pattern.pattern)

    # Display
    !isnothing(col.display_header) && (d["display_header"] = col.display_header)
    !isnothing(col.width) && (d["width"] = col.width)
    !isnothing(col.rotate_header) && (d["rotate_header"] = col.rotate_header)
    !isnothing(col.center_content) && (d["center_content"] = col.center_content)
    !col.wrap_text && (d["wrap_text"] = false)

    # Format rules
    if !isempty(col.format_rules)
        d["format_rules"] = [rule_to_dict(rule) for rule in col.format_rules]
    end

    d
end

"""Convert a format rule to a dictionary"""
function rule_to_dict(rule::Dict{Symbol, Any})::Dict{String, Any}
    d = Dict{String, Any}()
    for (k, v) in rule
        if k == :bg_color && isa(v, UInt32)
            d[string(k)] = string(v, base=16, pad=6)
        elseif k == :pattern && isa(v, Regex)
            d[string(k)] = v.pattern
        else
            d[string(k)] = v
        end
    end
    d
end

"""Convert a SheetConfig to a TOML-compatible dictionary"""
function sheet_config_to_dict(sheet::TableExport.SheetConfig)::Dict{String, Any}
    d = Dict{String, Any}(
        "name" => sheet.name
    )

    if !isnothing(sheet.source) && sheet.source isa String
        d["source"] = sheet.source
    end
    !isnothing(sheet.headers) && (d["headers"] = sheet.headers)
    !isnothing(sheet.title) && (d["title"] = sheet.title)
    !isnothing(sheet.subtitle) && (d["subtitle"] = sheet.subtitle)

    # Header formatting (only non-defaults)
    sheet.header_bg_color != 0x4472C4 && (d["header_bg_color"] = string(sheet.header_bg_color, base=16, pad=6))
    sheet.header_font_color != 0xFFFFFF && (d["header_font_color"] = string(sheet.header_font_color, base=16, pad=6))
    sheet.header_font_size != 11 && (d["header_font_size"] = sheet.header_font_size)
    sheet.header_height != 80.0 && (d["header_height"] = sheet.header_height)

    # Data formatting
    sheet.data_font_size != 10 && (d["data_font_size"] = sheet.data_font_size)
    !sheet.alternate_rows && (d["alternate_rows"] = false)
    sheet.alt_row_color != 0xE9EFF7 && (d["alt_row_color"] = string(sheet.alt_row_color, base=16, pad=6))

    # Layout
    !sheet.freeze_header && (d["freeze_header"] = false)
    !sheet.autofilter && (d["autofilter"] = false)

    # Auto-detection
    !sheet.auto_detect_booleans && (d["auto_detect_booleans"] = false)
    sheet.boolean_values != ["Ja", "Nein", "Yes", "No", "True", "False", "1", "0"] && (d["boolean_values"] = sheet.boolean_values)
    !sheet.auto_rotate_booleans && (d["auto_rotate_booleans"] = false)
    sheet.auto_boolean_width != 4.0 && (d["auto_boolean_width"] = sheet.auto_boolean_width)

    # Auto-coloring
    !sheet.auto_color_booleans && (d["auto_color_booleans"] = false)
    sheet.boolean_true_color != 0xC6EFCE && (d["boolean_true_color"] = string(sheet.boolean_true_color, base=16, pad=6))
    sheet.boolean_false_color != 0xFFC7CE && (d["boolean_false_color"] = string(sheet.boolean_false_color, base=16, pad=6))
    sheet.boolean_true_values != ["Ja", "Yes", "True", "1"] && (d["boolean_true_values"] = sheet.boolean_true_values)
    sheet.boolean_false_values != ["Nein", "No", "False", "0"] && (d["boolean_false_values"] = sheet.boolean_false_values)

    # Column sizing
    sheet.min_col_width != 8.0 && (d["min_col_width"] = sheet.min_col_width)
    sheet.max_col_width != 50.0 && (d["max_col_width"] = sheet.max_col_width)
    sheet.header_width_factor != 1.15 && (d["header_width_factor"] = sheet.header_width_factor)
    sheet.header_padding != 3.0 && (d["header_padding"] = sheet.header_padding)

    # Columns
    if !isempty(sheet.columns)
        d["columns"] = [column_config_to_dict(col) for col in sheet.columns]
    end

    d
end

"""Convert an ExportConfig to a TOML-compatible dictionary"""
function config_to_toml(config::TableExport.ExportConfig)::Dict{String, Any}
    Dict{String, Any}(
        "output_path" => config.output_path,
        "sheets" => [sheet_config_to_dict(sheet) for sheet in config.sheets]
    )
end

# ============================================================================
# Deserialization: TOML Dict → Julia structs
# ============================================================================

"""Parse a color string (hex) to UInt32"""
function parse_color(s::String)::UInt32
    # Remove leading "0x" if present
    s = startswith(s, "0x") ? s[3:end] : s
    parse(UInt32, s, base=16)
end

"""Convert a TOML dictionary to a format rule"""
function dict_to_rule(d::Dict{String, Any})::Dict{Symbol, Any}
    rule = Dict{Symbol, Any}()

    for (k, v) in d
        key = Symbol(k)
        if k == "bg_color"
            rule[key] = parse_color(v)
        elseif k == "pattern"
            rule[key] = Regex(v)
        else
            rule[key] = v
        end
    end

    rule
end

"""Convert a TOML dictionary to a ColumnConfig"""
function dict_to_column_config(d::Dict{String, Any})::TableExport.ColumnConfig
    col = TableExport.ColumnConfig()

    # Detection
    haskey(d, "index") && (col.index = d["index"])
    haskey(d, "header") && (col.header = d["header"])
    haskey(d, "header_pattern") && (col.header_pattern = Regex(d["header_pattern"]))

    # Display
    haskey(d, "display_header") && (col.display_header = d["display_header"])
    haskey(d, "width") && (col.width = Float64(d["width"]))
    haskey(d, "rotate_header") && (col.rotate_header = d["rotate_header"])
    haskey(d, "center_content") && (col.center_content = d["center_content"])
    haskey(d, "wrap_text") && (col.wrap_text = d["wrap_text"])

    # Format rules
    if haskey(d, "format_rules")
        col.format_rules = [dict_to_rule(rule) for rule in d["format_rules"]]
    end

    col
end

"""Convert a TOML dictionary to a SheetConfig"""
function dict_to_sheet_config(d::Dict{String, Any})::TableExport.SheetConfig
    sheet = TableExport.SheetConfig(name=d["name"])

    haskey(d, "source") && (sheet.source = d["source"])
    haskey(d, "headers") && (sheet.headers = d["headers"])
    haskey(d, "title") && (sheet.title = d["title"])
    haskey(d, "subtitle") && (sheet.subtitle = d["subtitle"])

    # Header formatting
    haskey(d, "header_bg_color") && (sheet.header_bg_color = parse_color(d["header_bg_color"]))
    haskey(d, "header_font_color") && (sheet.header_font_color = parse_color(d["header_font_color"]))
    haskey(d, "header_font_size") && (sheet.header_font_size = d["header_font_size"])
    haskey(d, "header_height") && (sheet.header_height = Float64(d["header_height"]))

    # Data formatting
    haskey(d, "data_font_size") && (sheet.data_font_size = d["data_font_size"])
    haskey(d, "alternate_rows") && (sheet.alternate_rows = d["alternate_rows"])
    haskey(d, "alt_row_color") && (sheet.alt_row_color = parse_color(d["alt_row_color"]))

    # Layout
    haskey(d, "freeze_header") && (sheet.freeze_header = d["freeze_header"])
    haskey(d, "autofilter") && (sheet.autofilter = d["autofilter"])

    # Auto-detection
    haskey(d, "auto_detect_booleans") && (sheet.auto_detect_booleans = d["auto_detect_booleans"])
    haskey(d, "boolean_values") && (sheet.boolean_values = d["boolean_values"])
    haskey(d, "auto_rotate_booleans") && (sheet.auto_rotate_booleans = d["auto_rotate_booleans"])
    haskey(d, "auto_boolean_width") && (sheet.auto_boolean_width = Float64(d["auto_boolean_width"]))

    # Auto-coloring
    haskey(d, "auto_color_booleans") && (sheet.auto_color_booleans = d["auto_color_booleans"])
    haskey(d, "boolean_true_color") && (sheet.boolean_true_color = parse_color(d["boolean_true_color"]))
    haskey(d, "boolean_false_color") && (sheet.boolean_false_color = parse_color(d["boolean_false_color"]))
    haskey(d, "boolean_true_values") && (sheet.boolean_true_values = d["boolean_true_values"])
    haskey(d, "boolean_false_values") && (sheet.boolean_false_values = d["boolean_false_values"])

    # Column sizing
    haskey(d, "min_col_width") && (sheet.min_col_width = Float64(d["min_col_width"]))
    haskey(d, "max_col_width") && (sheet.max_col_width = Float64(d["max_col_width"]))
    haskey(d, "header_width_factor") && (sheet.header_width_factor = Float64(d["header_width_factor"]))
    haskey(d, "header_padding") && (sheet.header_padding = Float64(d["header_padding"]))

    # Columns
    if haskey(d, "columns")
        sheet.columns = [dict_to_column_config(col) for col in d["columns"]]
    end

    sheet
end

"""Convert a TOML dictionary to an ExportConfig"""
function toml_to_config(d::Dict{String, Any})::TableExport.ExportConfig
    TableExport.ExportConfig(
        output_path=d["output_path"],
        sheets=[dict_to_sheet_config(sheet) for sheet in d["sheets"]]
    )
end

# ============================================================================
# File I/O
# ============================================================================

"""
Save an ExportConfig to a TOML file.

# Arguments
- `config::ExportConfig`: Configuration to save
- `toml_path::String`: Path to output TOML file
"""
function save_config(config::TableExport.ExportConfig, toml_path::String)
    toml_dict = config_to_toml(config)
    open(toml_path, "w") do io
        TOML.print(io, toml_dict)
    end
    println("Config saved to: $toml_path")
end

"""
Load an ExportConfig from a TOML file.

# Arguments
- `toml_path::String`: Path to TOML configuration file

Returns an ExportConfig ready to use with export_tables().
"""
function load_config(toml_path::String)::TableExport.ExportConfig
    toml_dict = TOML.parsefile(toml_path)
    toml_to_config(toml_dict)
end
