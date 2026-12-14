import SwiftUI

/// Applies native Apple Liquid Glass on iOS 26+ (Xcode 26 SDK) and falls back
/// to native `.regularMaterial` with subtle hairline border on earlier SDKs.
struct NativeGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if interactive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            fallbackSurface(content)
        }
        #else
        fallbackSurface(content)
        #endif
    }

    @ViewBuilder
    private func fallbackSurface(_ content: Content) -> some View {
        content
            .background(.regularMaterial, in: shape)
            .overlay(
                shape.strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.5)
            )
    }
}

extension View {
    func nativeGlassSurface<S: InsettableShape>(
        in shape: S = Capsule(),
        interactive: Bool = false
    ) -> some View {
        modifier(NativeGlassSurfaceModifier(shape: shape, interactive: interactive))
    }
}

/// Wraps sibling glass elements in `GlassEffectContainer` on iOS 26+ (Xcode 26 SDK).
struct NativeGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}
