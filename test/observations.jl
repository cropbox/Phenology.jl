# Fabricated wire-format examples, not redistributed observations.
@testset "JMA phenology adapter" begin
    # A Shift_JIS name is deliberately not valid UTF-8; numeric fields are ASCII.
    name = String(UInt8[0x82, 0xa0])
    header = "station,name,2018,rm,2019,rm,2020,rm,2021,rm,2022,rm,2023,rm,2024,e,normal,rm"
    values = "0,0,321,8,229,9,1215,7,401,3,402,4,403,6,410,8"
    payload = "5,$name\r\n$header\r\n662,$name,$values\r\n663,$name,$values\r\n"
    parse_table(text=payload) = Phenology._jma_phenology_table(text, 662, 5, 2018, 2025)
    result = parse_table()

    @test result.year == collect(2018:2025)
    @test isequal(result.doy, [missing, 80, 60, 349, 91, 92, 94, missing])
    @test isequal(result.monthday, [0, 321, 229, 1215, 401, 402, 403, missing])
    @test result.status == [:missing, :present, :present, :present,
                           :excluded, :excluded, :present, :missing]
    @test isequal(result.source_status, [0, 8, 9, 7, 3, 4, 6, missing])
    @test all(==(:jma_phenology), result.source)
    @test all(==(662), result.station)
    @test all(==(5), result.item)
    @test propertynames(result) == [:year, :doy, :monthday, :status,
                                    :source_status, :source, :station, :item]
    @test isequal(parse_table(codeunits(payload) |> collect), result)
    @test isequal(parse_table(replace(payload, "\r\n" => "\n")), result)
    @test isequal(parse_table(replace(payload, name => "station")), result)

    # Statistics at the right edge never become observations; nominal-year
    # December dates are not silently shifted into a guessed occurrence year.
    @test nrow(result) == 8
    @test result.doy[4] == dayofyear(Date(2021, 12, 15))
    @test_throws r"unrecognized" parse_table("<html>service unavailable</html>")
    @test_throws r"unrecognized" parse_table(replace(payload, "5," => "4,"; count=1))
    @test_throws r"duplicate year" parse_table(replace(payload, "2020,rm" => "2019,rm"))
    @test_throws r"no annual columns" parse_table("5,name\nstation,name,total,rm\n662,name,0,0")
    @test_throws r"exactly one row" parse_table(replace(payload, "662," => "661,"))
    @test_throws r"exactly one row" parse_table(replace(payload, "663," => "662,"))
    @test_throws r"truncated" parse_table("5,name\n$header\n662,name,0,0")
    for malformed in ("0,8", "321,0", "321,5", "abc,8", "-1,8")
        @test_throws r"invalid value/remark" parse_table(replace(payload, "321,8" => malformed))
    end
    for malformed in ("229,8", "431,8", "1301,8")
        @test_throws r"invalid month/day" parse_table(replace(payload, "321,8" => malformed))
    end

    # Invalid requests fail locally, without contacting JMA.
    for station in (true, 0, 1000, 47662)
        @test_throws ArgumentError retrieve(JMAPhenology; station, start=2020, stop=2021)
    end
    for item in (true, 0, 1000)
        @test_throws ArgumentError retrieve(JMAPhenology; station=662, item, start=2020, stop=2021)
    end
    for (start, stop) in ((1952, 2020), (2021, 2020), (2020, 10000), (true, 2020))
        @test_throws ArgumentError retrieve(JMAPhenology; station=662, start, stop)
    end
end
