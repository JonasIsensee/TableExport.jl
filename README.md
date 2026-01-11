# TableExport - Config-Driven Excel Export Tool

A flexible, configuration-driven Julia tool for creating professionally formatted Excel files from CSV data using LibXLSXWriter.jl.

## Key Features

✅ **Auto-Coloring** - Boolean columns automatically colored (Ja/Yes=green, Nein/No=red) - no config needed!
✅ **No Hardcoded Column Names** - All column-specific formatting is controlled via TOML config files
✅ **Auto-Detection** - Automatically detects boolean columns and applies smart formatting
✅ **Multi-Sheet Support** - Combine multiple CSV files into one Excel workbook
✅ **Content-Based Formatting** - Color-code cells based on their content
✅ **Config Generation** - Auto-generate editable config files from your data
✅ **Flexible Column Config** - Shorten headers, rotate text, adjust widths, center content

## Quick Start

### 1. Simple Export (Default Formatting)

```bash
./export_tables.jl reg.csv --output report.xlsx
```

This creates an Excel file with sensible defaults:
- Automatic column width sizing
- Boolean column detection with rotated headers
- Frozen header row and autofilter
- Title and timestamp

### 2. Multi-Sheet Export

```bash
./export_tables.jl reg.csv payments.csv --output event_report.xlsx
```

### 3. Generate Customizable Config

```bash
./export_tables.jl --generate-config reg.csv payments.csv \
                   --output report.xlsx \
                   --save-config my_config.toml
```

This creates `my_config.toml` with default settings that you can customize.

### 4. Export with Custom Config

```bash
./export_tables.jl --config my_config.toml
```

## Auto-Coloring (New!)

**Boolean columns are automatically colored without any configuration!**

By default:
- ✅ "Ja", "Yes", "True", "1" → Light Green background
- ❌ "Nein", "No", "False", "0" → Light Red background

This means your configs can be **much shorter**:

**Before (verbose)**:
```toml
[[sheets.columns]]
header = "Busfahrt Hinweg (10€)"
display_header = "Bus ▶"

  [[sheets.columns.format_rules]]
  values = ["Ja", "Yes"]
  bg_color = "C6EFCE"

  [[sheets.columns.format_rules]]
  values = ["Nein", "No"]
  bg_color = "FFC7CE"
```

**After (clean)**:
```toml
[[sheets.columns]]
header = "Busfahrt Hinweg (10€)"
display_header = "Bus ▶"
# Colors applied automatically!
```

### Customizing Auto-Colors

```toml
[[sheets]]
# Disable auto-coloring
auto_color_booleans = false

# Or customize the colors
boolean_true_color = "90EE90"   # Different green
boolean_false_color = "FFB6C1"  # Different red

# Or change which values are considered true/false
boolean_true_values = ["Ja", "Oui", "Sí"]
boolean_false_values = ["Nein", "Non", "No"]
```

### When Explicit Rules Override Auto-Colors

If you add explicit `format_rules` to a column, they take precedence:

```toml
[[sheets.columns]]
header = "Status"
# Custom rules override auto-coloring
  [[sheets.columns.format_rules]]
  value = "Ja"
  bg_color = "FFD700"  # Gold instead of default green
```

## Configuration File Format

Configuration files use TOML format and support extensive customization:

```toml
output_path = "report.xlsx"

[[sheets]]
name = "Registrations"
source = "reg.csv"
title = "Event Registration Overview"
subtitle = "Generated: {date}"  # {date} is auto-replaced

# Header styling
header_bg_color = "4472C4"      # Hex color (no 0x prefix)
header_font_color = "FFFFFF"
header_font_size = 11
header_height = 80.0

# Data styling
data_font_size = 10
alternate_rows = true
alt_row_color = "E9EFF7"

# Table behavior
freeze_header = true
autofilter = true

# Auto-detection for boolean columns
auto_detect_booleans = true
boolean_values = ["Ja", "Nein", "Yes", "No"]
auto_rotate_booleans = true
auto_boolean_width = 4.0

# Column-specific configuration
[[sheets.columns]]
header = "Busfahrt Hinweg (10€)"  # Match exact header
display_header = "Bus ▶"          # Shortened display name
width = 4.0
rotate_header = true
center_content = true

  # Content-based formatting rules
  [[sheets.columns.format_rules]]
  values = ["Ja", "Yes"]          # Exact match
  bg_color = "C6EFCE"             # Light green

  [[sheets.columns.format_rules]]
  values = ["Nein", "No"]
  bg_color = "FFC7CE"             # Light red

# Another column with pattern matching
[[sheets.columns]]
header = "Essen"
width = 15.0

  [[sheets.columns.format_rules]]
  contains = "vegan"              # Substring match
  bg_color = "E2EFDA"

  [[sheets.columns.format_rules]]
  contains = "vegetarisch"
  bg_color = "FFF2CC"

  [[sheets.columns.format_rules]]
  pattern = "^Alles$"             # Regex pattern
  bg_color = "FCE4D6"
```

### Column Detection Methods

You can match columns in three ways:

1. **Exact header match**: `header = "Column Name"`
2. **Column index**: `index = 3` (1-based)
3. **Regex pattern**: `header_pattern = ".*Email.*"` (matches any header containing "Email")

### Format Rule Matching

Format rules support multiple matching strategies:

- `value = "exact_match"` - Single exact value
- `values = ["option1", "option2"]` - Multiple exact values
- `contains = "substring"` - Substring match (case-insensitive)
- `pattern = "^regex$"` - Full regex pattern

## Configuration Options Reference

### Sheet-Level Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `name` | String | "Sheet1" | Sheet name in Excel (max 31 chars, auto-sanitized) |
| `source` | String | - | Path to CSV file |
| `title` | String | null | Title row (optional) |
| `subtitle` | String | null | Subtitle row (optional) |
| `header_bg_color` | Hex | "4472C4" | Header background color |
| `header_font_color` | Hex | "FFFFFF" | Header font color |
| `header_font_size` | Int | 11 | Header font size |
| `header_height` | Float | 80.0 | Header row height |
| `data_font_size` | Int | 10 | Data font size |
| `alternate_rows` | Bool | true | Alternate row coloring |
| `alt_row_color` | Hex | "E9EFF7" | Alternate row color |
| `freeze_header` | Bool | true | Freeze header row |
| `autofilter` | Bool | true | Enable autofilter |
| `auto_detect_booleans` | Bool | true | Auto-detect boolean columns |
| `boolean_values` | Array | ["Ja", "Nein", ...] | Values considered boolean |
| `auto_rotate_booleans` | Bool | true | Rotate boolean headers |
| `auto_boolean_width` | Float | 4.0 | Width for boolean columns |
| `auto_color_booleans` | Bool | true | Auto-color boolean values (green/red) |
| `boolean_true_color` | Hex | "C6EFCE" | Background color for true values |
| `boolean_false_color` | Hex | "FFC7CE" | Background color for false values |
| `boolean_true_values` | Array | ["Ja", "Yes", "True", "1"] | Values considered "true" |
| `boolean_false_values` | Array | ["Nein", "No", "False", "0"] | Values considered "false" |
| `min_col_width` | Float | 8.0 | Minimum column width |
| `max_col_width` | Float | 50.0 | Maximum column width |
| `header_width_factor` | Float | 1.15 | Multiplier for header length (accounts for larger header font) |
| `header_padding` | Float | 3.0 | Extra padding for headers to prevent text wrapping |

### Column-Level Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `header` | String | - | Exact header name to match |
| `index` | Int | - | Column index to match (1-based) |
| `header_pattern` | Regex | - | Regex pattern to match header |
| `display_header` | String | - | Shortened display name |
| `width` | Float | auto | Column width |
| `rotate_header` | Bool | auto | Rotate header 90° (omit for auto-detection) |
| `center_content` | Bool | auto | Center cell content (omit for auto-detection) |
| `wrap_text` | Bool | true | Wrap text in cells |
| `format_rules` | Array | [] | Content-based formatting rules |

**Important**: `rotate_header` and `center_content` support auto-detection:
- **Omit the field** → Auto-detect based on column content (boolean columns auto-rotate/center)
- **Set to `true`** → Force enabled regardless of content
- **Set to `false`** → Force disabled regardless of content

### Format Rule Options

| Option | Type | Description |
|--------|------|-------------|
| `value` | String | Exact value to match |
| `values` | Array | Multiple exact values |
| `contains` | String | Substring match (case-insensitive) |
| `pattern` | Regex | Regex pattern to match |
| `bg_color` | Hex | Background color for matched cells |

## Usage Examples

### Example 1: Registration List with Color Coding

```bash
# Generate base config
./export_tables.jl --generate-config reg.csv --save-config reg_config.toml

# Edit reg_config.toml to add color rules for food preferences
# Then export
./export_tables.jl --config reg_config.toml
```

**Adding colors to boolean columns while preserving auto-rotation:**

```toml
# CORRECT: Omit rotate_header to preserve auto-rotation
[[sheets.columns]]
header = "Busfahrt Hinweg (10€)"
# rotate_header is NOT specified → auto-detects as boolean → auto-rotates

  [[sheets.columns.format_rules]]
  values = ["Ja"]
  bg_color = "C6EFCE"

# WRONG: This disables auto-rotation
[[sheets.columns]]
header = "Busfahrt Rückweg (10€)"
rotate_header = false  # Explicitly set to false → no rotation

  [[sheets.columns.format_rules]]
  values = ["Ja"]
  bg_color = "C6EFCE"
```

### Example 2: Payment Status Report

```toml
[[sheets]]
name = "Payments"
source = "payments.csv"
auto_detect_booleans = false  # Don't treat numbers as booleans

[[sheets.columns]]
header = "Status"
center_content = true

  [[sheets.columns.format_rules]]
  contains = "paid"
  bg_color = "C6EFCE"  # Green

  [[sheets.columns.format_rules]]
  contains = "unpaid"
  bg_color = "FFC7CE"  # Red
```

### Example 3: Multi-Sheet Event Report

See `example_config.toml` for a complete working example combining registration and payment data.

## Programmatic Usage

You can also use the modules directly in Julia:

```julia
include("TableExport.jl")
include("ConfigIO.jl")
using .TableExport, .ConfigIO

# Create configuration programmatically
config = ExportConfig(
    output_path="report.xlsx",
    sheets=[
        SheetConfig(
            name="Data",
            source="data.csv",
            title="My Report",
            columns=[
                ColumnConfig(
                    header="Status",
                    center_content=true,
                    format_rules=[
                        Dict(:values => ["Active"], :bg_color => 0xC6EFCE),
                        Dict(:values => ["Inactive"], :bg_color => 0xFFC7CE)
                    ]
                )
            ]
        )
    ]
)

# Export
export_tables(config)

# Or save config for later editing
save_config(config, "my_config.toml")

# Load and use saved config
config = load_config("my_config.toml")
export_tables(config)

### In-memory data (no CSV)

You can skip intermediate CSV files and export in-memory tables:

```julia
include("TableExport.jl")
using .TableExport

rows = [
  ["Alice", "Yes"],
  ["Bob", "No"]
]

config = ExportConfig(
  output_path="report.xlsx",
  sheets=[
    SheetConfig(
      name="Live",
      headers=["Name", "Paid"],
      source=rows  # also accepts Matrix or SheetData(headers=..., rows=...)
    )
  ]
)

export_tables(config)
```
```

## Color Reference

Common colors (hex values without 0x prefix):

- **Blues**: `4472C4` (header blue), `E9EFF7` (light blue)
- **Greens**: `C6EFCE` (light green), `E2EFDA` (pale green), `70AD47` (medium green)
- **Reds**: `FFC7CE` (light red)
- **Yellows**: `FFF2CC` (light yellow), `FFEB9C` (medium yellow)
- **Oranges**: `FCE4D6` (light orange)

## Dependencies

- Julia 1.12+
- LibXLSXWriter.jl
- CSV.jl
- ArgParse.jl
- TOML (stdlib)
- Dates (stdlib)

## Installation

```bash
cd /workspace/table_export
julia --project -e 'using Pkg; Pkg.instantiate()'
chmod +x export_tables.jl
```

## License

This tool is provided as-is for use in your projects.

## Column Width Calculation

By default, column widths are calculated to fit both headers and content:

```
header_width = header_length × header_width_factor + header_padding
content_width = max_content_length + 2
column_width = max(header_width, content_width)
```

**Why the multiplier and padding?**
- Headers use a larger font (11pt) than data (10pt), needing ~15% more space
- Text wrap is enabled on headers, so being even slightly too narrow causes line breaks
- Excel column widths are approximate and font-dependent

**Seeing unwanted line breaks in headers?** Increase these values in your config:

```toml
[[sheets]]
header_width_factor = 1.2   # Default: 1.15 (20% wider)
header_padding = 4.0        # Default: 3.0 (more padding)
```

**Want narrower columns?** Decrease them (but headers may wrap):

```toml
[[sheets]]
header_width_factor = 1.0   # No font size adjustment
header_padding = 2.0        # Less padding
```

Or explicitly set column widths:

```toml
[[sheets.columns]]
header = "Vorname"
width = 12.0  # Force specific width
```

## Worksheet Name Rules

Excel has strict requirements for worksheet names:

- **Maximum 31 characters** - Longer names are automatically truncated
- **Prohibited characters**: `[ ] : * ? / \` - Automatically replaced with `_`
- **Cannot be empty** - Defaults to "Sheet" if empty

**The tool handles this automatically**:
- Names are sanitized when worksheets are created
- You'll see a warning if truncation occurs
- Generated configs use safe names from CSV filenames

**Example**:
```toml
[[sheets]]
name = "Event Registration Overview 2026"  # 33 chars
# Automatically truncated to: "Event Registration Overview 2"
```

## Tips & Tricks

1. **Start Simple**: Use default export first, then generate config and customize
2. **Reuse Configs**: Save configs for different report types
3. **Color Consistently**: Use the same color scheme across sheets
4. **Test Patterns**: Use `--generate-config` to see detected column names before writing patterns
5. **Boolean Detection**: If numeric columns are wrongly detected as boolean, set `auto_detect_booleans = false` for that sheet
6. **Header Wrapping**: If short headers are wrapping, increase `header_width_factor` and `header_padding`
7. **Sheet Names**: Keep worksheet names under 31 characters to avoid automatic truncation
