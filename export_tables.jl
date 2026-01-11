#!/usr/bin/env julia
"""
export_tables.jl - CLI tool for exporting CSV files to formatted Excel

Usage:
    # Export with an existing config file
    ./export_tables.jl --config example_config.toml

    # Generate a default config from CSV file(s)
    ./export_tables.jl --generate-config reg.csv payments.csv --output report.xlsx --save-config my_config.toml

    # Quick export with default settings (single sheet)
    ./export_tables.jl reg.csv --output report.xlsx

    # Quick export with multiple sheets
    ./export_tables.jl reg.csv payments.csv --output report.xlsx
"""

using ArgParse

# Load modules
include("TableExport.jl")
using .TableExport
include("ConfigIO.jl")  # Adds save_config, load_config, etc. to Main

function parse_commandline()
    s = ArgParseSettings(
        description="Export CSV files to professionally formatted Excel files",
        epilog="Examples:\n" *
               "  export_tables.jl --config my_config.toml\n" *
               "  export_tables.jl reg.csv --output report.xlsx\n" *
               "  export_tables.jl --generate-config data.csv --save-config config.toml\n"
    )

    @add_arg_table! s begin
        "--config", "-c"
            help = "Path to TOML configuration file"
            arg_type = String

        "--generate-config", "-g"
            help = "Generate default config from CSV files (don't export)"
            action = :store_true

        "--save-config", "-s"
            help = "Save generated config to this file"
            arg_type = String
            default = "export_config.toml"

        "--output", "-o"
            help = "Output Excel file path (for quick export or generated config)"
            arg_type = String

        "csv_files"
            help = "CSV files to process (for quick export or config generation)"
            nargs = '*'
            arg_type = String
    end

    return parse_args(s)
end

function main()
    args = parse_commandline()

    # Mode 1: Use existing config file
    if !isnothing(args["config"])
        config_path = args["config"]

        if !isfile(config_path)
            println("ERROR: Config file not found: $config_path")
            return 1
        end

        println("Loading configuration from: $config_path")
        config = load_config(config_path)

        println("Exporting to: $(config.output_path)")
        println("Sheets: $(length(config.sheets))")
        for (i, sheet) in enumerate(config.sheets)
            println("  [$i] $(sheet.name) ← $(sheet.source)")
        end

        output = export_tables(config)
        println("\n✓ Successfully created: $output")
        return 0
    end

    # Modes 2 & 3: Generate config or quick export
    csv_files = args["csv_files"]

    if isempty(csv_files)
        println("ERROR: No CSV files specified. Use --config or provide CSV files.")
        println("Run with --help for usage information.")
        return 1
    end

    # Validate CSV files exist
    for csv_file in csv_files
        if !isfile(csv_file)
            println("ERROR: CSV file not found: $csv_file")
            return 1
        end
    end

    # Determine output path
    output_path = if !isnothing(args["output"])
        args["output"]
    else
        # Default: use first CSV filename
        replace(csv_files[1], r"\.csv$"i => ".xlsx")
    end

    println("Analyzing CSV files...")
    config = generate_config(csv_files, output_path)

    # Mode 2: Generate config only
    if args["generate-config"]
        save_path = args["save-config"]
        save_config(config, save_path)
        println("\n✓ Default configuration saved to: $save_path")
        println("  Edit this file to customize formatting, then run:")
        println("  ./export_tables.jl --config $save_path")
        return 0
    end

    # Mode 3: Quick export with default settings
    println("\nExporting with default settings:")
    println("  Output: $output_path")
    println("  Sheets: $(length(config.sheets))")
    for (i, sheet) in enumerate(config.sheets)
        println("    [$i] $(sheet.name) ← $(sheet.source)")
    end

    output = export_tables(config)
    println("\n✓ Successfully created: $output")
    println("\nTip: To customize formatting, generate a config file:")
    println("  ./export_tables.jl --generate-config $(join(csv_files, " ")) --save-config my_config.toml")

    return 0
end

# Run if called as script
if abspath(PROGRAM_FILE) == @__FILE__
    exit(main())
end
