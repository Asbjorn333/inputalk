import Charts
import SwiftUI

struct HistoryStatisticsView: View {
    let activity: TranscriptionHistoryActivity
    @Binding var range: TranscriptionHistoryRange

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Stats period", selection: $range) {
                ForEach(TranscriptionHistoryRange.allCases, id: \.self) { period in
                    Text(period.title).tag(period)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Stats period")

            Text(bucketLabel)
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(Metric.allCases, id: \.self) { metric in
                    card(for: metric)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func card(for metric: Metric) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(metric.rawValue)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(metric.total(in: activity.selectedTotal))
                .font(.title2.weight(.semibold))
                .monospacedDigit()

            if activity.buckets.contains(where: { metric.value(in: $0.activity) != nil }) {
                Chart(activity.buckets) { bucket in
                    if let value = metric.value(in: bucket.activity) {
                        BarMark(
                            x: .value("Period", bucket.date, unit: activity.bucketUnit),
                            y: .value(metric.rawValue, value)
                        )
                        .foregroundStyle(metric.color)
                        .accessibilityLabel(bucket.date.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue(metric.dailyLabel(for: value))
                    }
                }
                .chartXScale(domain: activity.period.start...activity.period.end)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { mark in
                        if let date = mark.as(Date.self) {
                            AxisValueLabel(anchor: .top) {
                                Text(date, format: axisDateFormat)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { mark in
                        AxisGridLine()
                        if let value = mark.as(Double.self) {
                            AxisValueLabel(anchor: .leading) {
                                Text(metric.dailyLabel(for: value))
                            }
                        }
                    }
                }
                .accessibilityLabel(metric.rawValue)
                .frame(height: 76)
            } else {
                Text("No timed dictations in this period.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
    }

    private var bucketLabel: String {
        switch activity.bucketUnit {
        case .weekOfYear: "Weekly activity"
        case .month: "Monthly activity"
        case .year: "Yearly activity"
        default: "Daily activity"
        }
    }

    private var axisDateFormat: Date.FormatStyle {
        switch activity.bucketUnit {
        case .year: .dateTime.year()
        case .month: .dateTime.month(.abbreviated).year(.twoDigits)
        default: .dateTime.month(.abbreviated).day()
        }
    }

    private enum Metric: String, CaseIterable {
        case pace = "Talking rate"
        case time = "Talk time"
        case words = "Words dictated"
        case transcripts = "Dictations"

        var color: Color {
            switch self {
            case .pace: .blue
            case .time: .teal
            case .words: .indigo
            case .transcripts: .orange
            }
        }

        func value(in activity: TranscriptionActivity) -> Double? {
            switch self {
            case .pace: activity.timed.wordsPerMinute
            case .time: activity.timed.durationSeconds > 0 ? activity.timed.durationSeconds : nil
            case .words: Double(activity.wordCount)
            case .transcripts: Double(activity.transcriptCount)
            }
        }

        func total(in activity: TranscriptionActivity) -> String {
            switch self {
            case .pace:
                activity.timed.wordsPerMinute.map { dailyLabel(for: $0) } ?? "—"
            case .time:
                TranscriptionHistoryStore.formatDuration(activity.timed.durationSeconds)
            case .words:
                activity.wordCount.formatted()
            case .transcripts:
                activity.transcriptCount.formatted()
            }
        }

        func dailyLabel(for value: Double) -> String {
            switch self {
            case .pace:
                value.formatted(.number.precision(.fractionLength(0))) + " wpm"
            case .time:
                TranscriptionHistoryStore.formatDuration(value)
            case .words, .transcripts:
                value.formatted(.number.precision(.fractionLength(0...1)))
            }
        }
    }
}
