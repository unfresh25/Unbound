import Testing
@testable import UnboundCore

@Suite struct VDFTests {
    static let manifest = """
    "AppState"
    {
    \t"appid"\t\t"5037200"
    \t"name"\t\t"just volleyball"
    \t"StateFlags"\t\t"4"
    \t"installdir"\t\t"just volleyball"
    \t"LastPlayed"\t\t"1796921491"
    \t"SizeOnDisk"\t\t"292643668"
    \t"LastOwner"\t\t"76561198185567994"
    }
    """

    @Test func parsesManifest() throws {
        let root = try VDF.parse(Self.manifest)
        let app = try #require(root.object("AppState"))
        #expect(app.string("installdir") == "just volleyball")
        #expect(app.string("StateFlags") == "4")
        #expect(app.string("LastOwner") == "76561198185567994")
    }

    @Test func parsesLibraryFoldersWithEscapes() throws {
        let text = #"""
        "libraryfolders"
        {
        	"0"
        	{
        		"path"		"C:\\Program Files (x86)\\Steam"
        		"label"		"say \"hi\""
        	}
        }
        """#
        let folder = try #require(try VDF.parse(text).object(at: ["libraryfolders", "0"]))
        #expect(folder.string("path") == #"C:\Program Files (x86)\Steam"#)
        #expect(folder.string("label") == #"say "hi""#)
    }

    @Test func keysAreCaseInsensitive() throws {
        let text = """
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "Apps" { "5037200" { "playtime" "260" } } } } } }
        """
        let app = try VDF.parse(text).object(at: ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps", "5037200"])
        #expect(app?.string("Playtime") == "260")
    }

    @Test func skipsCommentsAndConditionals() throws {
        let text = """
        // a comment
        "root"
        {
            "k" "v" [$WIN32]
            // another
            "k2" "v2"
        }
        """
        let root = try #require(try VDF.parse(text).object("root"))
        #expect(root.string("k") == "v")
        #expect(root.string("k2") == "v2")
        #expect(root.entries.count == 2)
    }

    @Test func truncatedFileThrows() {
        #expect(throws: VDFError.unexpectedEnd) {
            try VDF.parse(#""AppState" { "appid" "1""#)
        }
    }

    @Test func firstOfRepeatedKeysWins() throws {
        let root = try VDF.parse(#""a" "1" "a" "2""#)
        #expect(root.string("a") == "1")
        #expect(root.entries.count == 2)
    }
}
