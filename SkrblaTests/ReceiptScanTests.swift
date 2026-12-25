//
//  ReceiptScanTests.swift
//  SkrblaTests
//

import CoreGraphics
import Testing
@testable import Skrbla

@MainActor
struct ReceiptScanTests {
    // MARK: - Pohyb paprsku

    @Test func beamStartsAtTopAndReachesBottom() {
        let motion = ReceiptScanMotion(photos: 1, sweep: 2)
        #expect(motion.moment(at: 0) == ReceiptScanMoment())
        #expect(motion.moment(at: -1) == ReceiptScanMoment())
        let bottom = motion.moment(at: 2)
        #expect(abs(bottom.beam - 1) < 0.001 && bottom.read == 1 && bottom.glow == 1)
    }

    @Test(arguments: [1, 2, 3])
    func nothingJumpsBetweenFrames(_ photos: Int) {
        let motion = ReceiptScanMotion(photos: photos, sweep: 2)
        var last = motion.moment(at: 0)
        for frame in 1...(60 * 30) {
            let next = motion.moment(at: Double(frame) / 60)
            #expect(abs(next.beam - last.beam) < 0.05)
            // Zhasnout se smí jen to, co už není vidět.
            #expect(next.read >= last.read || last.glow < 0.05)
            // Fotka se mění, jen když je celá mimo obrazovku.
            #expect(next.photo == last.photo || (abs(last.slide) > 0.8 && abs(next.slide) > 0.8))
            last = next
        }
    }

    @Test func rowsStayLitOnTheWayBack() {
        let motion = ReceiptScanMotion(photos: 1, sweep: 2)
        let down = motion.moment(at: 1), back = motion.moment(at: 2.6)
        #expect(down.read == down.beam && down.read < 1)
        #expect(back.beam < 1 && back.read == 1 && back.glow == 1)
        #expect(motion.moment(at: 3.99).glow < 0.05)
    }

    @Test func photosTakeTurns() {
        let motion = ReceiptScanMotion(photos: 3, sweep: 2)
        let seen = (0..<4).map { motion.moment(at: (Double($0) + 0.5) * motion.cycle).photo }
        #expect(seen == [0, 1, 2, 0])
        // První fotka už na místě je.
        #expect(motion.moment(at: 0).slide == 0)
    }

    @Test func singlePhotoNeverSlidesAway() {
        let motion = ReceiptScanMotion(photos: 1, sweep: 2)
        #expect(stride(from: 0.0, to: 20, by: 0.05).allSatisfy { motion.moment(at: $0).slide == 0 })
    }

    @Test func missingPhotosBehaveAsOne() {
        #expect(ReceiptScanMotion(photos: 0, sweep: 2).moment(at: 100).photo == 0)
    }

    // MARK: - Rozměry

    private let phone = CGSize(width: 402, height: 520)

    @Test func ordinaryPhotoFitsWhole() {
        let stage = ReceiptScanStage(size: phone, aspects: [0.75])
        let photo = stage.photo(0.75)
        #expect(abs(photo.content.height - photo.window.height) < 0.001 && photo.content.width == photo.window.width)
        #expect(abs(photo.window.width / photo.window.height - 0.75) < 0.001)
    }

    @Test func longReceiptStaysWideAndScrolls() {
        let stage = ReceiptScanStage(size: phone, aspects: [0.2])
        let photo = stage.photo(0.2)
        #expect(photo.window.width > 170)
        #expect(photo.content.height > photo.window.height)
        // Nahoře začátek, dole konec.
        #expect(photo.scroll(at: 0) == 0)
        #expect(abs(photo.scroll(at: 1) - (photo.window.height - photo.content.height)) < 0.001)
    }

    @Test(arguments: [CGSize(width: 402, height: 520), CGSize(width: 874, height: 190), CGSize(width: 320, height: 240), CGSize(width: 1000, height: 1100)])
    func everythingFitsOnStage(_ size: CGSize) {
        let aspects: [CGFloat] = [0.1, 0.75, 1, 3]
        let stage = ReceiptScanStage(size: size, aspects: aspects)
        #expect(stage.top >= 0 && stage.mascot > 0)
        for aspect in aspects {
            let window = stage.photo(aspect).window
            #expect(window.width > 0 && window.height > 0)
            #expect(window.width <= size.width - 40)
            #expect(stage.photoTop + window.height <= size.height + 0.001)
        }
    }

    @Test func emptyStageDoesNotBreak() {
        let stage = ReceiptScanStage(size: .zero, aspects: [])
        #expect(stage.mascot == 0 && stage.photo(0.5).window.width >= 0 && stage.photo(0).window.height >= 0)
    }

    // MARK: - Řádky

    @Test func nameAndPriceAreOneRow() {
        let rows = ReceiptScanPhoto.rows(from: [
            CGRect(x: 0.7, y: 0.21, width: 0.2, height: 0.03),
            CGRect(x: 0.1, y: 0.3, width: 0.4, height: 0.03),
            CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.03)
        ])
        #expect(rows.count == 2)
        #expect(abs(rows[0].minX - 0.1) < 0.001 && abs(rows[0].maxX - 0.9) < 0.001)
        #expect(abs(rows[1].minY - 0.3) < 0.001)
    }

    @Test func tightRowsStaySeparate() {
        let boxes = (0..<12).map { CGRect(x: 0.1, y: 0.1 + Double($0) * 0.03, width: 0.6, height: 0.032) }
        #expect(ReceiptScanPhoto.rows(from: boxes).count == 12)
    }

    @Test func noTextMeansNoRows() {
        #expect(ReceiptScanPhoto.rows(from: []).isEmpty)
    }

    // MARK: - Nepovedený sken

    @Test func readableReceiptIsNotAProblem() {
        #expect(ReceiptProblem(receipt(items: 2, isLegible: true)) == nil)
    }

    @Test func unclearReceiptSaysWhatToDo() throws {
        let blurry = try #require(ReceiptProblem(receipt(items: 2, isLegible: false)))
        let unreadable = try #require(ReceiptProblem(receipt(items: 0, isLegible: false)))
        let empty = try #require(ReceiptProblem(receipt(items: 0, isLegible: true)))
        #expect(blurry.title == "Fotka je špatně čitelná" && blurry.detail.contains("položky projdi"))
        #expect(unreadable.title == blurry.title && !unreadable.detail.contains("položky"))
        #expect(empty.title == "Na fotce nejsou položky")
        #expect([blurry, unreadable, empty].allSatisfy { $0.feeling == .puzzled })
    }

    @Test func errorsKeepTheirMessage() {
        let offline = ReceiptProblem(ServerError.offline)
        #expect(offline == .failed(ServerError.offline.message) && offline.detail == ServerError.offline.message)
        #expect(ReceiptProblem(ChatMediaProblem.unreadable) == .unopened(ChatMediaProblem.unreadable.detail))
        #expect(offline.feeling == .beaten)
    }

    @Test func failedScanStopsInPlace() {
        let moment = ReceiptScanMoment(photo: 1, beam: 0.4, read: 0.4, glow: 1, slide: 0.6)
        #expect(moment.stopped() == ReceiptScanMoment(photo: 1, beam: 0.4, read: 0.4, glow: 0, slide: 0))
    }

    @Test func headShakeCalmsDown() {
        #expect(ReceiptScanMotion.shake(after: 0) == 0 && ReceiptScanMotion.shake(after: 1) == 0 && ReceiptScanMotion.shake(after: 60) == 0)
        let swing = stride(from: 0.0, to: 1, by: 0.01).map(ReceiptScanMotion.shake)
        #expect(swing.max()! > 0.5 && swing.min()! < -0.3 && swing.allSatisfy { abs($0) <= 1 })
    }

    private func receipt(items: Int, isLegible: Bool) -> ReceiptRead {
        ReceiptRead(
            merchant: "", total: 0, category: "Jídlo", isLegible: isLegible,
            items: (0..<items).map { ExpenseItem(name: "Položka \($0)", total: 10) }
        )
    }
}
