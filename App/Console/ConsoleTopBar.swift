import SwiftUI

/// The strip along the top of every screen: the time on the left, the controller icon on the right
/// while one is connected.
struct ConsoleTopBar: View {
    @Environment(ConsoleModel.self) private var model

    var body: some View {
        HStack {
            ConsoleClock()
            Spacer()
            if model.input.controllerConnected {
                Image(.iconController)
                    .resizable()
                    .frame(width: 22, height: 22)
                    .accessibilityLabel("Mando conectado")
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color.consoleSoft)
        .padding(.horizontal, 34)
        .frame(height: 64)
        .leavesForLaunch()
    }
}

/// The time in the user's own format, updated on the minute.
struct ConsoleClock: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date, format: .dateTime.hour().minute())
                .monospacedDigit()
        }
    }
}
