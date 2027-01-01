//
//  ReceiptScanView.swift
//  Skrbla
//
//  Vyfocení účtenky, čtení na serveru a kontrola položek.
//

import AVFoundation
import PhotosUI
import SwiftUI

struct ReceiptScanView: View {
    /// Částka výdaje, ke kterému položky patří. `nil` = ještě žádnou nemá.
    let expected: Double?
    /// Nový výdaj částku z účtenky převezme, uložený si nechá svoji.
    let takesReceiptTotal: Bool
    let doneTitle: String
    /// Druhý údaj je účtenka přečtená teď, při úpravě uložených položek chybí.
    let onDone: ([ExpenseItem], ReceiptRead?) -> Void
    let onClose: () -> Void

    @ObservedObject private var session = ServerSession.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @State private var phase: Phase
    @State private var reading: Task<Void, Never>?
    /// Fotky poslané na server, po chybě jdou poslat znovu.
    @State private var sent: [Data] = []
    @State private var scanned: [ReceiptScanPhoto] = []
    @State private var outcome: ReceiptScanningView.Outcome?
    @State private var picked: [PhotosPickerItem] = []
    @State private var isPicking = false
    @State private var isShooting = false
    @State private var isCameraDenied = false
    @State private var failure: String?

    private enum Phase {
        case start
        case reading
        case items([ExpenseItem], ReceiptRead?)
    }

    /// S uloženými položkami začne rovnou jejich úpravou.
    init(
        items: [ExpenseItem] = [], expected: Double?, takesReceiptTotal: Bool, doneTitle: String,
        onDone: @escaping ([ExpenseItem], ReceiptRead?) -> Void, onClose: @escaping () -> Void
    ) {
        self.expected = expected
        self.takesReceiptTotal = takesReceiptTotal
        self.doneTitle = doneTitle
        self.onDone = onDone
        self.onClose = onClose
        _phase = State(initialValue: items.isEmpty ? .start : .items(items, nil))
    }

    var body: some View {
        ZStack {
            PanelStyle.background(colorScheme).ignoresSafeArea()
            switch phase {
            case .start:
                start
            case .reading:
                progress
            case .items(let items, let receipt):
                let receiptTotal = takesReceiptTotal ? receipt?.total : nil
                ReceiptItemsView(
                    items: items,
                    expected: receiptTotal ?? expected,
                    expectedTitle: receiptTotal == nil ? "Výdaj" : "Na účtence",
                    isLegible: receipt?.isLegible ?? true,
                    newCategory: receipt?.expenseCategory ?? items.first?.category ?? .other,
                    doneTitle: doneTitle,
                    onDone: { onDone($0, receipt) },
                    onRescan: { show(.start) },
                    onClose: onClose
                )
            }
        }
        .photosPicker(isPresented: $isPicking, selection: $picked, maxSelectionCount: ReceiptReader.maxPhotos, selectionBehavior: .ordered, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            read {
                var photos: [Data] = []
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { throw ChatMediaProblem.unreadable }
                    photos.append(data)
                }
                return photos
            }
        }
        .fullScreenCover(isPresented: $isShooting) {
            ReceiptCamera { pages in
                isShooting = false
                guard !pages.isEmpty else { return }
                guard pages.count <= ReceiptReader.maxPhotos else {
                    failure = "Účtenku vyfoť nejvýš na \(ReceiptReader.maxPhotos) fotky."
                    show(.start)
                    return
                }
                read {
                    await Task.detached { pages.compactMap { $0.jpegData(compressionQuality: 0.9) } }.value
                }
            }
            .ignoresSafeArea()
            .hiddenWhenLocked()
        }
        .alert("Fotoaparát není povolený", isPresented: $isCameraDenied) {
            Button("Otevřít Nastavení") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Zrušit", role: .cancel) {}
        } message: {
            Text("Účtenku vyfotíš, až Skrble povolíš fotoaparát.")
        }
        .onDisappear { reading?.cancel() }
    }

    // MARK: - Začátek

    private var start: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "doc.text.viewfinder")
                    .font(.system(size: 52, weight: .medium))
                    .foregroundStyle(SkrblaTheme.positive(colorScheme))
                    .padding(.top, 48)
                    .accessibilityHidden(true)
                Text(session.user == nil ? "Účtenky potřebují účet Skrbla" : "Vyfoť účtenku")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(session.user == nil
                    ? "Fotku čte server. Přihlas se v záložce Zprávy a pak to zkus znovu."
                    : "Skrbla z ní přečte obchod, datum, částku a jednotlivé položky. Dlouhou účtenku vyfoť po částech, nejvýš na \(ReceiptReader.maxPhotos) fotky.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let failure { SkrblaFailureNote(message: failure) }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .top) { ReceiptHeader(title: "Účtenka", onClose: onClose) }
        .safeAreaBar(edge: .bottom) {
            if session.user != nil {
                VStack(spacing: 12) {
                    if ReceiptCamera.isSupported {
                        ReceiptButton(title: "Vyfotit", systemImage: "camera.fill", action: shoot)
                    }
                    ReceiptButton(title: "Vybrat z fotek", systemImage: "photo", isProminent: !ReceiptCamera.isSupported, action: pick)
                    Text("Fotku přečte externí umělá inteligence a\u{00A0}může si ji nechat až 30 dní. Skrbla ji neukládá.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
    }

    private var progress: some View {
        VStack(spacing: 0) {
            ReceiptScanningView(photos: scanned, outcome: outcome)
            if case .failed(let problem) = outcome {
                ReceiptProblemPanel(problem: problem, onRetry: retry, onShoot: shoot, onPick: pick, onContinue: review)
                    .layoutPriority(1)
                    // Text počká, až mu fotka uvolní místo.
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.25)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))
                    ))
            }
        }
        .safeAreaBar(edge: .top) {
            ReceiptHeader(title: "Účtenka") {
                reading?.cancel()
                show(.start)
            }
        }
    }

    // MARK: - Čtení

    private func shoot() {
        failure = nil
        if [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video)) {
            isCameraDenied = true
        } else {
            isShooting = true
        }
    }

    private func pick() {
        failure = nil
        isPicking = true
    }

    private func read(_ load: @escaping () async throws -> [Data]) {
        scanned = []
        scan {
            var photos: [Data] = []
            for original in try await load() {
                // Dost bodů i na drobné písmo dlouhé účtenky a bez polohy z původní fotky.
                guard let photo = await ChatMediaPrep.photo(original, side: 3072) else { throw ChatMediaProblem.unreadable }
                photos.append(photo)
            }
            return photos
        }
    }

    private func retry() {
        let photos = sent
        scan { photos }
    }

    /// Položky z nečitelné fotky k opravě. Bez přečtené částky zůstane ta zadaná.
    private func review(_ receipt: ReceiptRead) {
        show(.items(receipt.items, receipt.total > 0 ? receipt : nil))
    }

    private func scan(_ load: @escaping () async throws -> [Data]) {
        failure = nil
        withAnimation(.smooth(duration: 0.4)) { outcome = nil }
        show(.reading)
        reading?.cancel()
        reading = Task {
            // Bez připojení přijde chyba hned a pokus by nebyl vidět.
            let earliestFailure = ContinuousClock.now + .seconds(1.2)
            do {
                let ready = try await load()
                guard !Task.isCancelled else { return }
                sent = ready
                // Řádky pro animaci se hledají, zatímco už čte server.
                async let answer = ReceiptReader.read(ready)
                if scanned.isEmpty {
                    let prepared = await ReceiptScanPhoto.prepare(ready)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.3)) { scanned = prepared }
                }
                let receipt = try await answer
                guard !Task.isCancelled else { return }
                if let problem = ReceiptProblem(receipt) {
                    fail(problem)
                } else {
                    withAnimation(.bouncy(duration: 0.45)) { outcome = .found(receipt.items.count) }
                    try await Task.sleep(for: .seconds(0.9))
                    show(.items(receipt.items, receipt))
                }
            } catch {
                try? await Task.sleep(until: earliestFailure)
                guard !Task.isCancelled else { return }
                if session.user == nil {
                    // Přihlášení mezitím vypršelo, další pokus by nepomohl.
                    failure = error.localizedDescription
                    show(.start)
                } else {
                    fail(ReceiptProblem(error))
                }
            }
        }
    }

    private func fail(_ problem: ReceiptProblem) {
        withAnimation(.smooth(duration: 0.5)) { outcome = .failed(problem) }
    }

    private func show(_ phase: Phase) {
        withAnimation(.easeInOut(duration: 0.25)) { self.phase = phase }
    }
}

struct ReceiptHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        GlassIconButton(systemImage: "xmark", label: "Zavřít", action: onClose)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay { Text(title).font(.headline).accessibilityAddTraits(.isHeader) }
            .padding(.horizontal, 16)
            .padding(.top, 16)
    }
}

struct ReceiptButton: View {
    let title: String
    var systemImage: String?
    var isProminent = true
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(isProminent ? AnyShapeStyle(SkrblaTheme.ink) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(isProminent ? AnyShapeStyle(SkrblaTheme.lime) : AnyShapeStyle(.primary.opacity(0.1)), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(SkrblaPressStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }
}
