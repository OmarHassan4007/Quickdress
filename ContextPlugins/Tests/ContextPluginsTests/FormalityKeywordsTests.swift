import XCTest
import ContextPlugins

final class FormalityKeywordsTests: XCTestCase {
    func testListMatchesTheDesignSpecification() {
        XCTAssertEqual(FormalityKeywords.english, [
            "interview", "presentation", "defense", "defence", "viva",
            "conference", "ceremony", "graduation", "wedding", "formal",
        ])
        XCTAssertEqual(FormalityKeywords.arabic, ["مقابلة", "عرض", "مؤتمر", "حفل", "تخرج", "فرح"])
        XCTAssertEqual(FormalityKeywords.all.count, 16)
    }

    func testFormalTitlesAreDetectedIgnoringCase() {
        let formal = [
            "Group presentation",
            "INTERVIEW with Valeo",
            "Job interviews",
            "Thesis defence",
            "Thesis defense",
            "Viva",
            "Annual conference",
            "Graduation ceremony",
            "Wedding",
            "Formal dinner",
            "حفل تخرج",
            "مقابلة عمل",
            "المؤتمر السنوي",
            "فرح أختي",
            "عرض المشروع",
            "مُقابلة",
        ]
        for title in formal {
            XCTAssertTrue(FormalityKeywords.isFormal(title), title)
        }
    }

    func testEverydayTitlesAreNotFormal() {
        let everyday = ["Informal lunch", "Meeting", "Gym", "Coffee with Sara", "Football", "Lecture", ""]
        for title in everyday {
            XCTAssertFalse(FormalityKeywords.isFormal(title), title)
        }
    }
}
