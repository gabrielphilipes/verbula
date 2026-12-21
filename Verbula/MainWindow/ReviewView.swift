import Capabilities
import Study
import SwiftUI
import Translate

/// J1 · Revisão, Proposta B (canvas frames `j1-b-inicio`, `j1-b`, `j1-b-verso`, `j1-b-captura`,
/// `j1-b-fim`, `j1-b-em-dia`, `.doan/canvases/3-main-window.html`; phase 3a S1 and S6). The start
/// screen while no session runs, the focus session otherwise (`ReviewFlow`). Every count comes
/// from `ReviewCenter`, the one source of "para hoje" (criterion 22).
struct ReviewView: View {
    let flow: ReviewFlow
    let pair: LanguagePair
    let capabilities: LanguageCapabilities
    /// "Traduzir…" of the empty state: the same as the J2 empty state's (criterion 46).
    let translate: () -> Void
    /// "Ver vocabulário" of `j1-b-em-dia` (criterion 45).
    let showVocabulary: () -> Void

    var body: some View {
        if let session = flow.session {
            ReviewFocusView(
                flow: flow,
                session: session,
                pair: pair,
                capabilities: capabilities
            )
            // A new session (the "errei" round) starts on a fresh card view.
            .id(ObjectIdentifier(session))
        } else {
            ReviewStartView(flow: flow, translate: translate, showVocabulary: showVocabulary)
        }
    }
}

/// `j1-b-inicio`, `j1-b-em-dia` and the empty state (AD-117), with the title "Revisão" and today's
/// date in the toolbar.
private struct ReviewStartView: View {
    let flow: ReviewFlow
    let translate: () -> Void
    let showVocabulary: () -> Void

    private var reviews: ReviewCenter { flow.reviews }

    var body: some View {
        let day = reviews.day
        Group {
            if let id = reviews.activeLanguageID {
                let words = reviews.vocabulary.words(studyLanguageID: id)
                if words.isEmpty {
                    ReviewEmptyView(translate: translate)
                } else if let queue = reviews.todayQueue, !queue.isEmpty {
                    start(queue: queue, words: words, day: day)
                } else {
                    upToDate(studyLanguageID: id)
                }
            } else {
                Color.clear
            }
        }
        .navigationTitle(String(localized: "Revisão"))
        .navigationSubtitle(ReviewFormatting.today(day.now, calendar: day.calendar))
    }

    // MARK: Início (criterion 3)

    private func start(queue: ReviewQueue, words: [VocabularyWord], day: ReviewDay) -> some View {
        let byID = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let next = queue.wordIDs.prefix(3).compactMap { byID[$0] }
        return ReviewCenteredScroll {
            // `.start-hero`: 18 pt between the blocks, centred.
            VStack(spacing: 18) {
                Text(ReviewFormatting.cardsForToday(queue.count))
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    figure("\(queue.reviewsCount)", String(localized: "revisões"))
                    figure("\(queue.newCount)", String(localized: "palavras novas"))
                    figure(ReviewFormatting.minutes(queue.estimatedMinutes), String(localized: "minutos"))
                }
                upNext(next, remaining: queue.count - next.count, day: day)
                VStack(spacing: 10) {
                    Button(action: flow.startToday) {
                        HStack(spacing: 8) {
                            Text(String(localized: "Começar em foco"))
                            Text(verbatim: "↩")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.85))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!flow.canSave)
                    if !flow.canSave {
                        // Assumptions, criterion 48 (pattern AD-065).
                        ReviewWarningLine(String(localized: "O vocabulário não está sendo salvo neste Mac."))
                    }
                    Text(String(localized: "Espaço revela · 1 a 4 respondem · Esc sai do foco"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .background(Color.reviewContent)
    }

    /// One box of `.start-split`: the number and what it counts.
    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.primary)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(width: 120)
        .padding(.vertical, 10)
        .background(Color.reviewCard, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor).opacity(0.6)))
        .accessibilityElement(children: .combine)
    }

    /// `.upnext`: the first three cards with their translation and status, then "e mais <n>".
    private func upNext(_ words: [VocabularyWord], remaining: Int, day: ReviewDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(words) { word in
                let status = ReviewStatus.of(word.review, day: day)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(word.lemma)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(word.translation)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ReviewFormatting.dotColor(status))
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(status.label)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .accessibilityElement(children: .combine)
            }
            if remaining > 0 {
                Text(ReviewFormatting.andMore(remaining))
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: 420, alignment: .leading)
        .background(Color.reviewCard, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor).opacity(0.6)))
    }

    // MARK: Em dia (criteria 44, 45)

    private func upToDate(studyLanguageID: UUID) -> some View {
        let tomorrow = reviews.tomorrowQueue?.count ?? 0
        let completed = StudyStats.completedDays(
            logs: reviews.vocabulary.reviewLogs(studyLanguageID: studyLanguageID),
            calendar: reviews.calendar,
            now: reviews.now
        )
        return ReviewCenteredScroll {
            // `.empty` with 12 pt between the lines.
            VStack(spacing: 12) {
                ReviewCheckmark()
                Text(String(localized: "Tudo revisado por hoje"))
                    .font(.system(size: 17, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(ReviewFormatting.upToDate(tomorrow: tomorrow, completedDays: completed))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(String(localized: "Ver vocabulário"), action: showVocabulary)
                    Button(String(localized: "Adiantar a revisão de amanhã"), action: flow.startAhead)
                        .disabled(!flow.canReviewAhead)
                }
                .padding(.top, 4)
                if !flow.canSave {
                    ReviewWarningLine(String(localized: "O vocabulário não está sendo salvo neste Mac."))
                }
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .background(Color.reviewContent)
    }
}

/// J1 with the active language without words (AD-117, criterion 46), in the pattern of `j2-b-vazio`:
/// "Traduzir…" does the same as the J2's, with the current A3 shortcut (none when it was cleared).
private struct ReviewEmptyView: View {
    let translate: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.on.square")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(String(localized: "Nenhuma palavra para revisar ainda"))
                .font(.system(size: 17, weight: .semibold))
                .multilineTextAlignment(.center)
            Text(String(localized: "Salve palavras pelo card da tradução para revisá-las aqui."))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            HStack(spacing: 8) {
                Button(String(localized: "Traduzir…"), action: translate)
                Keycap(for: .openPanel)
            }
            .padding(.top, 4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

/// `.okmark`: the green check of `j1-b-fim` and `j1-b-em-dia`.
struct ReviewCheckmark: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(Color(nsColor: .systemGreen))
            .frame(width: 52, height: 52)
            .background(Color(nsColor: .systemGreen).opacity(0.14), in: Circle())
            .accessibilityHidden(true)
    }
}

/// One line with the cause (pattern AD-065): the save failure of an answer (criterion 16) and the
/// in-memory vocabulary (criterion 48).
struct ReviewWarningLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .symbolRenderingMode(.multicolor)
            .multilineTextAlignment(.center)
    }
}

/// Content centred in the window and scrolling when it does not fit (criterion 62: 760×388 to full
/// screen; the sentence and the back wrap and scroll).
struct ReviewCenteredScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
