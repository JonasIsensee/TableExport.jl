using Test

include("../TableExport.jl")
using .TableExport

@testset "prepare_sheet_data sources" begin
    sheet = SheetConfig(name="Matrix", headers=["H1", "H2"], source=["a" "b"; "c" "d"])
    headers, rows = TableExport.prepare_sheet_data(sheet)
    @test headers == ["H1", "H2"]
    @test rows == [["a", "b"], ["c", "d"]]

    vectors = [["x", "y"], ["z"]]
    sheet2 = SheetConfig(name="Vecs", source=vectors)
    headers2, rows2 = TableExport.prepare_sheet_data(sheet2)
    @test headers2 == ["Column 1", "Column 2"]
    @test rows2[2][2] == ""

    data = SheetData(headers=["A", "B"], rows=[Any[1, true], Any[missing, "no"]])
    sheet3 = SheetConfig(name="Wrapped", source=data)
    headers3, rows3 = TableExport.prepare_sheet_data(sheet3)
    @test headers3 == ["A", "B"]
    @test rows3[1] == ["1", "true"]
    @test rows3[2] == ["", "no"]
end

@testset "header mismatch throws" begin
    bad_sheet = SheetConfig(name="Bad", source=["a" "b"], headers=["only"])
    @test_throws ArgumentError TableExport.prepare_sheet_data(bad_sheet)

    bad_sheet2 = SheetConfig(name="BadWrapped", source=SheetData(headers=["A", "B"], rows=[["1"]]))
    @test_throws ArgumentError TableExport.prepare_sheet_data(bad_sheet2)

    bad_vec = SheetConfig(name="BadVec", source=[["a", "b", "c"]], headers=["h1", "h2"])
    @test_throws ArgumentError TableExport.prepare_sheet_data(bad_vec)
end

@testset "exports with in-memory data" begin
    mktempdir() do dir
        path = joinpath(dir, "mem.xlsx")
        sheet = SheetConfig(name="Live", headers=["Name", "Paid"], source=["Alice" "Yes"; "Bob" "No"])
        config = ExportConfig(output_path=path, sheets=[sheet])
        result = export_tables(config)
        @test result == path
        @test isfile(path)
    end
end
