import SwiftUI
import UnboundCore

/// One achievement, as in the game page mockup: the 52 pt icon, the name over the description
/// and the date at the right. A pending one shows Steam's grey icon and a dimmed name; a hidden
/// pending one is only "Logro oculto" with a padlock.
struct AchievementRow: View {
    let achievement: Achievement
    let item: LibraryItem
    var focused = false

    @Environment(\.locale) private var locale

    private var isSecret: Bool { achievement.hidden && !achievement.isUnlocked }

    var body: some View {
        HStack(spacing: 14) {
            AchievementIcon(achievement: achievement, item: item)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if isSecret { Text("Logro oculto") } else { Text(verbatim: achievement.name) }
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(achievement.isUnlocked ? Color.consoleInk : Color.consoleMute)
                .lineLimit(1)
                if !isSecret, !achievement.description.isEmpty {
                    Text(verbatim: achievement.description)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.consoleMute)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let date = achievement.unlockedAt {
                Text(verbatim: AchievementDate.text(date, locale: locale))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.consoleMute)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .overlay {
            // The focus is a 2 pt white ring that appears at once: no slide, no fade.
            if focused {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.consoleInk, lineWidth: 2)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityValue(achievement.isUnlocked ? Text("Conseguido") : Text("Pendiente"))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }
}

/// The achievement's icon: the colour one once unlocked, the grey one while pending, a padlock
/// for a hidden pending one. Decoded off the main thread and kept in memory, so a row scrolled
/// back into view shows it at once.
struct AchievementIcon: View {
    let achievement: Achievement
    let item: LibraryItem

    @Environment(ConsoleModel.self) private var model
    @State private var loaded: (key: String, image: CGImage)?

    static let size: CGFloat = 52
    private static let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    /// Nil for a hidden pending achievement, which never shows its real icon.
    private var key: String? {
        if achievement.hidden, !achievement.isUnlocked { return nil }
        let file = achievement.isUnlocked ? achievement.icon : achievement.iconGray
        return file.isEmpty ? nil : "\(item.artKey)/\(file)"
    }

    var body: some View {
        let key = key
        let image = loaded?.key == key ? loaded?.image : key.flatMap(AchievementIconCache.image)
        ZStack {
            Self.shape.fill(Color.white.opacity(0.06))
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
            } else if key == nil {
                Image(.iconLock)
                    .resizable()
                    .frame(width: 22, height: 22)
                    .foregroundStyle(Color.consoleMute)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .clipShape(Self.shape)
        .overlay(Self.shape.strokeBorder(Color.consoleLine, lineWidth: 0.5))
        .task(id: key) {
            guard let key, AchievementIconCache.image(for: key) == nil,
                  let url = await model.achievementIcon(achievement, for: item),
                  let decoded = await ArtworkDecoder.decode(url, maxPixel: Int(Self.size * 2)),
                  !Task.isCancelled else { return }
            AchievementIconCache.store(decoded, for: key)
            loaded = (key, decoded)
        }
        .accessibilityHidden(true)
    }
}

private enum AchievementIconCache {
    final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 300
        return cache
    }()

    static func image(for key: String) -> CGImage? {
        cache.object(forKey: key as NSString)?.image
    }

    static func store(_ image: CGImage, for key: String) {
        cache.setObject(Entry(image), forKey: key as NSString)
    }
}

/// "Logros · 41 de 63" and the percentage over a thin blue bar. Only shown when the progress is known.
struct AchievementProgressBar: View {
    let progress: AchievementProgress

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Logros · \(progress.unlocked) de \(progress.total)")
                Spacer()
                Text(verbatim: (Double(progress.percent) / 100).formatted(.percent))
            }
            .textCase(.uppercase)
            .font(.system(size: 11, weight: .bold))
            .tracking(0.77)
            .monospacedDigit()
            .foregroundStyle(Color.consoleInk)
            Capsule()
                .fill(.white.opacity(0.18))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(GenreTabs.ring)
                            .frame(width: geo.size.width * fraction)
                    }
                }
                .clipShape(Capsule())
        }
        .accessibilityElement(children: .combine)
    }

    private var fraction: CGFloat {
        progress.total == 0 ? 0 : CGFloat(progress.unlocked) / CGFloat(progress.total)
    }
}

/// When an achievement was unlocked: "hace 3 días" within a week, then the short date ("12 nov"),
/// with the year only when it isn't this one.
enum AchievementDate {
    static func text(_ date: Date, now: Date = .now, locale: Locale) -> String {
        let date = min(date, now)
        if now.timeIntervalSince(date) < 7 * 24 * 60 * 60 {
            let formatter = RelativeDateTimeFormatter()
            formatter.dateTimeStyle = .named
            formatter.locale = locale
            return formatter.localizedString(for: date, relativeTo: now)
        }
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(locale)
        if !Calendar.current.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return date.formatted(style)
    }
}
