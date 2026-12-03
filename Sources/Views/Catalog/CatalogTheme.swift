import SwiftUI

// MARK: - Catalog Theme
//
// Design tokens and the small shared components of the Catalog's visual system, so every
// surface uses the same radii, spacing and chips instead of re-deriving them. Phase 1 of the
// Catalog revamp: nothing here changes behaviour, it is the vocabulary the screens are built from.

enum CatalogTheme {
    enum Space { static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24 }
    enum Radius { static let chip: CGFloat = 6, control: CGFloat = 8, card: CGFloat = 12 }

    /// A hairline that adapts to light/dark.
    static let stroke = Color.primary.opacity(0.08)
    /// Raised surface behind cards.
    static let surface = Color(nsColor: .controlBackgroundColor)
}

// MARK: Card

/// A rounded, softly outlined surface — the building block of dashboards and detail headers.
struct CatalogCard<Content: View>: View {
    var padding: CGFloat = CatalogTheme.Space.l
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: CatalogTheme.Radius.card, style: .continuous).fill(CatalogTheme.surface))
            .overlay(RoundedRectangle(cornerRadius: CatalogTheme.Radius.card, style: .continuous).stroke(CatalogTheme.stroke))
    }
}

// MARK: Chip

/// A compact status / metadata chip, tinted by meaning.
struct StatusChip: View {
    let text: String
    var systemImage: String?
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 9, weight: .semibold)) }
            Text(text).lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(tint.opacity(0.14)))
    }
}

// MARK: Header & empty state

/// A section title with an optional subtitle and trailing accessory.
struct CatalogHeader<Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            accessory()
        }
    }
}

extension CatalogHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() })
    }
}

/// The right-hand pane's frame: a quiet header naming what is selected, then the content.
/// One container for every detail/inspector so they share width, background and header.
struct InspectorContainer<Content: View>: View {
    let kind: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(kind.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, CatalogTheme.Space.l).padding(.vertical, CatalogTheme.Space.s)
            Divider()
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.background)
    }
}
