//
//  RecordBanner.swift
//  Workout__iOS
//

import SwiftUI

/// "NEW RECORD" slab shown over the workout page for a moment. It never takes touches.
struct RecordBanner: View {
    /// How long one record stays on screen.
    static let duration: Duration = .seconds(2.5)

    let event: RecordEvent

    private static let title = "NEW RECORD"
    private static let unsavedNote = "Unlock Pro to save it"

    /// "18 reps — Pull-ups" or "62 s — Plank".
    private static func detail(for event: RecordEvent) -> String {
        "\(event.value) \(event.unit == .sec ? "s" : "reps") — \(event.exercise)"
    }

    /// The banner text as VoiceOver announces it.
    static func announcement(for event: RecordEvent) -> String {
        [title, detail(for: event), event.saved ? nil : unsavedNote]
            .compactMap { $0 }
            .joined(separator: ". ")
    }

    var body: some View {
        // A rubber slab, so it reads on every station colour and on the lower field.
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: ParkTheme.grid * 1.5) {
            // The station chip shape, always lime, with a trophy.
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ParkTheme.lime)
                .frame(width: 56, height: 56)
                .overlay {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(ParkTheme.ink)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title)
                    .font(ParkTheme.display(28, relativeTo: .title))
                    .foregroundStyle(ParkTheme.chalk)
                Text(Self.detail(for: event))
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .foregroundStyle(ParkTheme.chalk)
                    .lineLimit(2)
                if !event.saved {
                    Text(Self.unsavedNote)
                        .font(ParkTheme.label(.footnote, weight: .medium))
                        .foregroundStyle(ParkTheme.lime)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(ParkTheme.grid * 1.5)
        .background(ParkTheme.rubber, in: shape)
        .overlay(shape.strokeBorder(ParkTheme.chalk.opacity(0.14), lineWidth: 1))
        .frame(maxWidth: ParkTheme.columnWidth)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Record banners") {
    VStack(spacing: 12) {
        RecordBanner(event: RecordEvent(exercise: "Pull-ups", value: 18, unit: .reps, saved: true))
        RecordBanner(event: RecordEvent(exercise: "Plank", value: 62, unit: .sec, saved: false))
    }
    .padding(ParkTheme.margin)
    .background(ParkTheme.lime)
}
