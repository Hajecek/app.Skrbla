//
//  ReceiptScanMotion.swift
//  Skrbla
//
//  Pohyb a rozměry skenu účtenky. Jen výpočty z času a místa, nic se tu nekreslí.
//

import Foundation

/// Jeden okamžik skenu.
struct ReceiptScanMoment: Equatable {
    /// Která fotka je na řadě.
    var photo = 0
    /// Kde na fotce je paprsek, 0 nahoře a 1 dole.
    var beam = 0.0
    /// Kam až je fotka přečtená, 0 nahoře a 1 dole.
    var read = 0.0
    /// Jak silně přečtené řádky svítí.
    var glow = 1.0
    /// Posun fotky do strany v šířkách obrazovky: 1 čeká vpravo, 0 je na místě, -1 odjela vlevo.
    var slide = 0.0

    /// Server odpověděl, svítí celá účtenka a je vidět její konec s částkou.
    static let finished = ReceiptScanMoment(beam: 1, read: 1)

    /// Bez pohybu: paprsek stojí v půlce.
    func still() -> ReceiptScanMoment {
        ReceiptScanMoment(photo: photo, beam: 0.5, read: 0.5, slide: slide)
    }

    /// Sken se nepovedl: fotka zůstane, kde je, a řádky zhasnou.
    func stopped() -> ReceiptScanMoment {
        ReceiptScanMoment(photo: photo, beam: beam, read: read, glow: 0)
    }
}

/// Paprsek jede dolů a zpátky, potom přijde další fotka.
struct ReceiptScanMotion {
    let photos: Int
    /// Vteřiny na jeden průjezd.
    let sweep: Double

    /// Příjezd i odjezd fotky, s jedinou fotkou není co střídat.
    private var change: Double { photos > 1 ? 0.4 : 0 }
    var cycle: Double { 2 * sweep + 2 * change }

    /// Zavrtění hlavou, -1 až 1. Do vteřiny se uklidní.
    static func shake(after time: Double) -> Double {
        guard time > 0, time < 1 else { return 0 }
        return sin(time * 6 * .pi) * (1 - time) * (1 - time)
    }

    func moment(at time: Double) -> ReceiptScanMoment {
        guard time > 0, sweep > 0 else { return ReceiptScanMoment() }
        let round = Int(time / cycle)
        let elapsed = time - Double(round) * cycle
        let down = elapsed - change, up = down - sweep, leaving = up - sweep

        var moment = ReceiptScanMoment(photo: round % max(1, photos))
        if down < 0 {
            // První fotka už na místě je.
            moment.slide = round == 0 ? 0 : 1 - Ease.outCubic(elapsed / change)
        } else if up < 0 {
            moment.beam = Ease.inOut(down / sweep)
            moment.read = moment.beam
        } else {
            moment.beam = 1 - Ease.inOut(up / sweep)
            moment.read = 1
            // Řádky zhasnou, než se začne znovu.
            moment.glow = 1 - Ease.inOut((up / sweep - 0.7) / 0.3)
            if leaving > 0, change > 0 { moment.slide = -Ease.inCubic(leaving / change) }
        }
        return moment
    }
}

/// Kolik místa dostane maskot a fotka pod ním.
struct ReceiptScanStage {
    struct Photo: Equatable {
        /// Viditelná část.
        var window: CGSize
        /// Celá fotka, u dlouhé účtenky vyšší než okno.
        var content: CGSize

        /// Posun dlouhé účtenky, aby v okně byl vždycky kousek pod paprskem.
        func scroll(at beam: Double) -> CGFloat { (window.height - content.height) * beam }
    }

    let mascot: CGFloat
    /// Volné místo nad maskotem.
    let top: CGFloat
    /// Horní okraj fotky, maskot přes něj kouká.
    var photoTop: CGFloat { top + mascot * Self.overhang }
    /// Vteřiny na jeden průjezd, dlouhá účtenka se čte pomaleji.
    let sweep: Double

    private let width: CGFloat
    private let height: CGFloat

    private static let overhang = 0.84

    /// `aspects` jsou poměry šířky k výšce všech fotek, aby maskot při střídání neposkakoval.
    init(size: CGSize, aspects: [CGFloat]) {
        mascot = max(0, min(160, size.height * 0.34, size.width * 0.42))
        width = max(0, min(size.width - 48, 340))
        height = max(0, size.height - mascot * Self.overhang - 8)
        let photos = aspects.map { [width, height] in Self.photo($0, width: width, height: height) }
        let tallest = photos.map(\.window.height).max() ?? 0
        top = max(0, (size.height - mascot * Self.overhang - tallest) / 2)
        let longest = photos.map { $0.window.height > 0 ? $0.content.height / $0.window.height : 1 }.max() ?? 1
        sweep = 2.2 * min(2, longest)
    }

    func photo(_ aspect: CGFloat) -> Photo { Self.photo(aspect, width: width, height: height) }

    private static func photo(_ aspect: CGFloat, width: CGFloat, height: CGFloat) -> Photo {
        let aspect = max(0.05, aspect)
        // Dlouhá účtenka by se do výšky vešla jen jako nečitelný proužek.
        let fitted = max(min(width, height * aspect), width * 0.55)
        let content = CGSize(width: fitted, height: fitted / aspect)
        return Photo(window: CGSize(width: fitted, height: min(height, content.height)), content: content)
    }
}
