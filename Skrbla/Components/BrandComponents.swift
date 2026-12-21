//
//  BrandComponents.swift
//  Skrbla
//

import SwiftUI

struct UserAvatarView: View {
    let user: LocalUser?
    var size: CGFloat = 44
    var showsBorder: Bool = true
    /// Adresa fotky. Vlastní účet si ji najde sám.
    var photo: String?

    @ObservedObject private var session = ServerSession.shared

    private var photoURL: String? {
        if let photo { return photo }
        guard let account = session.user, account.email == user?.email else { return nil }
        return account.avatarUrl
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            SkrblaTheme.primaryDeep,
                            SkrblaTheme.secondary
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(user?.initials ?? "S")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white)
            if let photoURL { RemotePhoto(url: photoURL) }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if showsBorder {
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
            }
        }
    }
}

/// Fotka z adresy. Drží se v paměti, takže při posouvání seznamu neproblikne.
private struct RemotePhoto: View {
    let url: String

    @State private var loaded: (url: String, image: UIImage)?
    private static let cache = NSCache<NSString, UIImage>()

    var body: some View {
        let image = loaded?.url == url ? loaded?.image : Self.cache.object(forKey: url as NSString)
        Color.clear
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .task(id: url) {
                guard Self.cache.object(forKey: url as NSString) == nil, let address = URL(string: url),
                      let (data, _) = try? await URLSession.shared.data(from: address),
                      let image = await UIImage(data: data)?.byPreparingForDisplay() else { return }
                Self.cache.setObject(image, forKey: url as NSString)
                loaded = (url, image)
            }
    }
}

struct HomeTopArchGlow: View {
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height: CGFloat = 380

            ZStack(alignment: .top) {
                LinearGradient(
                    stops: [
                        .init(color: SkrblaTheme.primary.opacity(0.28), location: 0),
                        .init(color: SkrblaTheme.secondary.opacity(0.16), location: 0.34),
                        .init(color: SkrblaTheme.secondary.opacity(0.07), location: 0.58),
                        .init(color: SkrblaTheme.secondary.opacity(0.02), location: 0.8),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                LinearGradient(
                    colors: [
                        SkrblaTheme.primaryDeep.opacity(0.14),
                        SkrblaTheme.primaryDeep.opacity(0.04),
                        .clear
                    ],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            }
            .frame(width: width, height: height)
            .mask {
                HomeTopArchShape()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .white, location: 0),
                                .init(color: .white, location: 0.45),
                                .init(color: .white.opacity(0.55), location: 0.72),
                                .init(color: .white.opacity(0.15), location: 0.9),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .frame(width: width, height: height, alignment: .top)
        }
        .frame(height: 380)
    }
}

private struct HomeTopArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.58))
        path.addQuadCurve(
            to: CGPoint(x: 0, y: rect.maxY * 0.58),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        path.closeSubpath()
        return path
    }
}

extension View {
    @ViewBuilder
    func homeListSectionSpacing() -> some View {
        if #available(iOS 17.0, *) {
            self.listSectionSpacing(8)
        } else {
            self
        }
    }
}
