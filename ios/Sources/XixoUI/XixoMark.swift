import SwiftUI

struct XixoMark: View {
    var size: CGFloat = 32

    var body: some View {
        RoundedRectangle(cornerRadius: size * 96 / 460, style: .continuous)
            .fill(Color(red: 74 / 255, green: 75 / 255, blue: 226 / 255))
            .overlay {
                Crossing()
                    .stroke(.white, style: StrokeStyle(lineWidth: size * 46 / 460, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel("xixo")
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Crossing: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / 460
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * scale, y: rect.minY + y * scale) }

        var path = Path()
        path.move(to: point(109, 160))
        path.addLine(to: point(230, 303))
        path.addLine(to: point(351, 160))
        path.move(to: point(109, 300))
        path.addLine(to: point(230, 157))
        path.addLine(to: point(351, 300))
        return path
    }
}
