// Community feature requests and voting.

import SwiftUI

struct SuggestionsListView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding private var searchText: String
    @Binding private var isSearchPresented: Bool
    @FocusState private var isSearchFocused: Bool
    @State private var viewModel = SuggestionsViewModel()
    @State private var presentedSheet: SuggestionsSheet?
    @State private var selectedSuggestion: Suggestion?
    @State private var displayedSuggestions: [Suggestion] = []
    @State private var reorderTask: Task<Void, Never>?
    @State private var selectedFilter: SuggestionFeedFilter = .active
    @State private var selectedSort: SuggestionSort = .mostVotes
    @State private var editingSuggestion: Suggestion?
    @State private var pendingDeletion: Suggestion?
    @State private var confirmsAccountDeletion = false
    @State private var initialComposerTitle: String

    init(
        opensComposer: Bool = false,
        initialComposerTitle: String = "",
        searchText: Binding<String> = .constant(""),
        isSearchPresented: Binding<Bool> = .constant(false)
    ) {
        _searchText = searchText
        _isSearchPresented = isSearchPresented
        _presentedSheet = State(initialValue: opensComposer ? .add : nil)
        _initialComposerTitle = State(initialValue: initialComposerTitle)
    }

    private var suggestionsRevision: [SuggestionRevision] {
        viewModel.suggestions.map(SuggestionRevision.init)
    }

    private var feedSuggestions: [Suggestion] {
        viewModel.suggestions
            .filter { !viewModel.isOwnerBlocked($0.ownerID) }
            .filter { selectedFilter.includes($0, currentUserID: viewModel.currentUserID) }
            .sorted(by: selectedSort.areInIncreasingOrder)
    }

    private var searchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingSuggestions: [Suggestion] {
        let query = searchQuery
        guard isSearchPresented, !query.isEmpty else { return displayedSuggestions }
        return displayedSuggestions.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.description.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        presentedContent
            .task { await viewModel.openFeedback() }
            .onChange(of: isSearchPresented) { _, presented in
                if !presented { isSearchFocused = false }
            }
            .onChange(of: suggestionsRevision, initial: true) { _, _ in
                stageSuggestionUpdate(feedSuggestions)
            }
            .onChange(of: selectedFilter) { _, _ in
                stageSuggestionUpdate(feedSuggestions)
            }
            .onChange(of: selectedSort) { _, _ in
                stageSuggestionUpdate(feedSuggestions)
            }
            .onChange(of: viewModel.blockedOwnerIDs) { _, _ in
                stageSuggestionUpdate(feedSuggestions)
            }
            .onChange(of: viewModel.currentUserID) { _, userID in
                if userID.isEmpty && selectedFilter == .mine { selectedFilter = .active }
                stageSuggestionUpdate(feedSuggestions)
            }
            .onDisappear {
                reorderTask?.cancel()
            }
            .confirmationDialog(
                "Delete this feedback?",
                isPresented: deletionConfirmationBinding,
                titleVisibility: .visible
            ) {
                Button("Delete Feedback", role: .destructive) {
                    guard let pendingDeletion else { return }
                    viewModel.deleteSuggestion(pendingDeletion)
                    self.pendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone.")
            }
            .confirmationDialog("Delete your feedback account?", isPresented: $confirmsAccountDeletion) {
                Button("Request Deletion", role: .destructive) {
                    Task { await viewModel.requestAccountDeletion() }
                }
            } message: {
                Text("We’ll delete your feedback account, posts, votes, and reports within 30 days. Open Feedback for confirmation. Your projects stay on your device.")
            }
            .alert(item: $viewModel.notice) { notice in
                Alert(
                    title: Text(notice.title),
                    message: Text(notice.message),
                    dismissButton: .default(Text("OK"))
                )
            }
    }

    private var suggestionsContent: some View {
        let matches = matchingSuggestions
        return ScrollView {
            LazyVStack(spacing: 12) {
                SuggestionFilterBar(selectedFilter: $selectedFilter)
                    .padding(.bottom, 2)

                if viewModel.deletionPending {
                    ContentUnavailableView {
                        Label("Deletion Requested", systemImage: "clock")
                    } description: {
                        Text("We’ll process your request within 30 days.")
                    } actions: {
                        Button("Check Status") { Task { await viewModel.openFeedback() } }
                    }
                } else if viewModel.isRequestingDeletion {
                    ProgressView("Submitting request…")
                } else if viewModel.feedUnavailable && displayedSuggestions.isEmpty {
                    ContentUnavailableView {
                        Label("Feedback Unavailable", systemImage: "wifi.exclamationmark")
                    } actions: {
                        Button("Try Again") { viewModel.listenToSuggestions() }
                    }
                } else if viewModel.isLoadingFeed && displayedSuggestions.isEmpty {
                    ProgressView("Loading feedback…")
                        .frame(maxWidth: .infinity, minHeight: 220)
                } else if matches.isEmpty && isSearchPresented && !searchQuery.isEmpty {
                    ContentUnavailableView.search(text: searchQuery)
                } else if matches.isEmpty {
                    emptyState
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                } else {
                    ForEach(matches) { suggestion in
                        SuggestionCard(
                            suggestion: suggestion,
                            isVoted: viewModel.isVoted(suggestion),
                            isOwned: suggestion.ownerID == viewModel.currentUserID,
                            onOpen: { selectedSuggestion = suggestion },
                            onVote: { viewModel.toggleVote(for: suggestion) },
                            onEdit: { editingSuggestion = suggestion },
                            onDelete: { pendingDeletion = suggestion }
                        )
                        .disabled(viewModel.currentUserID.isEmpty)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
        }
        .scrollIndicators(.hidden)
        .refreshable { await viewModel.openFeedback() }
        .background { MotionaryTheme.background(for: colorScheme).ignoresSafeArea() }
        .safeAreaInset(edge: .top, spacing: 0) {
            if isSearchPresented {
                MotionarySearchField(
                    prompt: "Search feedback", accessibilityIdentifier: "feedback-search-field",
                    searchText: $searchText, isSearchPresented: isSearchPresented, focus: $isSearchFocused
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background { MotionaryTheme.background(for: colorScheme) }
            }
        }
        .navigationTitle("Feedback")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { suggestionsToolbar }
    }

    @ToolbarContentBuilder
    private var suggestionsToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                sortMenuContent
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .accessibilityLabel("Sort feedback")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button { presentedSheet = .add } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Send feedback")
            .disabled(viewModel.currentUserID.isEmpty)
        }
    }

    @ViewBuilder
    private var sortMenuContent: some View {
        Section("Sort") {
            Picker("Sort", selection: $selectedSort) {
                ForEach(SuggestionSort.allCases) { sort in
                    Label(sort.title, systemImage: sort.systemImage)
                        .tag(sort)
                }
            }
        }

        if !viewModel.blockedOwnerIDs.isEmpty {
            Section("Safety") {
                Button("Unblock All Users", systemImage: "person.crop.circle.badge.checkmark") {
                    viewModel.unblockAllOwners()
                    stageSuggestionUpdate(feedSuggestions)
                }
            }
        }

        Section("Community") {
            Link(destination: SuggestionContentPolicy.communityURL) {
                Label("Community Standards", systemImage: "checkmark.shield")
            }
            if !viewModel.currentUserID.isEmpty {
                ShareLink(item: viewModel.currentUserID) {
                    Label("Share My Anonymous ID", systemImage: "person.text.rectangle")
                }
                Button("Delete Feedback Account", systemImage: "trash", role: .destructive) {
                    confirmsAccountDeletion = true
                }
                .tint(.red)
                .disabled(viewModel.isRequestingDeletion || viewModel.deletionPending)
            }
        }
    }

    private var presentedContent: some View {
        suggestionsContent
            .sheet(item: $presentedSheet, onDismiss: { initialComposerTitle = "" }) { destination in
                switch destination {
                case .add:
                    AddSuggestionView(viewModel: viewModel, initialTitle: initialComposerTitle)
                }
            }
            .sheet(item: $editingSuggestion) { suggestion in
                EditSuggestionView(suggestion: suggestion, viewModel: viewModel)
            }
            .fullScreenCover(item: $selectedSuggestion) { suggestion in
                SuggestionDetailView(suggestion: suggestion, viewModel: viewModel)
            }
    }

    private var deletionConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        )
    }

    private func stageSuggestionUpdate(_ latest: [Suggestion]) {
        reorderTask?.cancel()
        guard !displayedSuggestions.isEmpty else {
            withAnimation(.smooth) {
                displayedSuggestions = latest
            }
            return
        }

        let latestByID = Dictionary(uniqueKeysWithValues: latest.compactMap { suggestion in
            suggestion.id.map { ($0, suggestion) }
        })
        let existingIDs = Set(displayedSuggestions.compactMap(\.id))
        let updatedInPlace = displayedSuggestions.compactMap { suggestion in
            guard let id = suggestion.id else { return suggestion }
            return latestByID[id]
        } + latest.filter { suggestion in
            guard let id = suggestion.id else { return true }
            return !existingIDs.contains(id)
        }

        withAnimation(.snappy(duration: 0.28)) {
            displayedSuggestions = updatedInPlace
        }

        reorderTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.42)) {
                displayedSuggestions = latest
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "lightbulb.max")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(MotionaryTheme.accent)

            Text(displayedSuggestions.isEmpty && !viewModel.suggestions.isEmpty ? "Nothing here yet" : "Start the conversation")
                .font(.headline)
                .foregroundStyle(MotionaryTheme.textPrimary)

            Text(
                displayedSuggestions.isEmpty && !viewModel.suggestions.isEmpty
                    ? "No feedback matches the selected filter."
                    : "Share an idea or report a bug and let the community vote on it."
            )
                .font(.subheadline)
                .foregroundStyle(MotionaryTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity, minHeight: 300)
        .padding(24)
    }
}

private enum SuggestionsSheet: String, Identifiable {
    case add

    var id: String { rawValue }
}

private enum SuggestionFeedFilter: String, CaseIterable, Identifiable {
    case active
    case marked
    case inProgress
    case later
    case done
    case mine

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: "All"
        case .marked: "Marked"
        case .inProgress: "In Progress"
        case .later: "Later"
        case .done: "Done"
        case .mine: "Mine"
        }
    }

    var systemImage: String {
        switch self {
        case .active: "rectangle.stack"
        case .marked: SuggestionStatus.marked.systemImage
        case .inProgress: SuggestionStatus.inProgress.systemImage
        case .later: SuggestionStatus.later.systemImage
        case .done: SuggestionStatus.done.systemImage
        case .mine: "person.fill"
        }
    }

    func includes(_ suggestion: Suggestion, currentUserID: String) -> Bool {
        switch self {
        case .active:
            [.normal, .marked, .inProgress, .later].contains(suggestion.resolvedStatus)
        case .marked:
            suggestion.resolvedStatus == .marked
        case .inProgress:
            suggestion.resolvedStatus == .inProgress
        case .later:
            suggestion.resolvedStatus == .later
        case .done:
            suggestion.resolvedStatus == .done
        case .mine:
            suggestion.ownerID == currentUserID
        }
    }
}

private struct SuggestionFilterBar: View {
    @Binding var selectedFilter: SuggestionFeedFilter
    @State private var hapticTrigger = 0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(SuggestionFeedFilter.allCases) { filter in
                    Button {
                        selectedFilter = filter
                        hapticTrigger += 1
                    } label: {
                        Label(filter.title, systemImage: filter.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .foregroundStyle(selectedFilter == filter ? MotionaryTheme.foregroundOnAccent : MotionaryTheme.textSecondary)
                            .background(
                                selectedFilter == filter ? MotionaryTheme.accent : Color.primary.opacity(0.07),
                                in: Capsule(style: .continuous)
                            )
                            .motionaryGlass()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedFilter == filter ? .isSelected : [])
                }
            }
            .padding(.horizontal, 1)
        }
        .sensoryFeedback(.selection, trigger: hapticTrigger)
    }
}

private enum SuggestionSort: String, CaseIterable, Identifiable {
    case mostVotes
    case newest
    case leastVotes
    case title
    case status

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mostVotes: "Most Votes"
        case .newest: "Newest"
        case .leastVotes: "Least Votes"
        case .title: "Title"
        case .status: "Status"
        }
    }

    var systemImage: String {
        switch self {
        case .mostVotes: "arrow.up"
        case .newest: "clock"
        case .leastVotes: "arrow.down"
        case .title: "textformat"
        case .status: "tag"
        }
    }

    func areInIncreasingOrder(_ lhs: Suggestion, _ rhs: Suggestion) -> Bool {
        switch self {
        case .mostVotes:
            if lhs.votes != rhs.votes { return lhs.votes > rhs.votes }
            if lhs.resolvedStatus.sortOrder != rhs.resolvedStatus.sortOrder {
                return lhs.resolvedStatus.sortOrder < rhs.resolvedStatus.sortOrder
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        case .newest:
            if lhs.createdAt?.dateValue() == rhs.createdAt?.dateValue() {
                return (lhs.id ?? "") > (rhs.id ?? "")
            }
            return (lhs.createdAt?.dateValue() ?? .distantPast) > (rhs.createdAt?.dateValue() ?? .distantPast)
        case .leastVotes:
            return lhs.votes == rhs.votes ? lhs.title < rhs.title : lhs.votes < rhs.votes
        case .title:
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        case .status:
            return lhs.resolvedStatus.sortOrder == rhs.resolvedStatus.sortOrder
                ? lhs.votes > rhs.votes
                : lhs.resolvedStatus.sortOrder < rhs.resolvedStatus.sortOrder
        }
    }
}

private struct SuggestionRevision: Equatable {
    let id: String?
    let title: String
    let description: String
    let votes: Int
    let ownerID: String?
    let normalizationKey: String?
    let votedUsers: [String]
    let status: SuggestionStatus

    init(_ suggestion: Suggestion) {
        id = suggestion.id
        title = suggestion.title
        description = suggestion.description
        votes = suggestion.votes
        ownerID = suggestion.ownerID
        normalizationKey = suggestion.normalizationKey
        votedUsers = suggestion.legacyVotedUsers
        status = suggestion.resolvedStatus
    }
}

private struct SuggestionCard: View {
    let suggestion: Suggestion
    let isVoted: Bool
    let isOwned: Bool
    let onOpen: () -> Void
    let onVote: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var hapticTrigger = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button {
                hapticTrigger.toggle()
                onVote()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: isVoted ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                        .font(.caption.weight(.bold))
                    Text(suggestion.votes, format: .number)
                        .font(.headline.monospacedDigit())
                        .contentTransition(.numericText())
                }
                .foregroundStyle(isVoted ? MotionaryTheme.foregroundOnAccent : MotionaryTheme.accent)
                .frame(width: 52, height: 58)
                .background(
                    isVoted ? MotionaryTheme.accent : Color.primary.opacity(0.07),
                    in: .rect(cornerRadius: 14, style: .continuous)
                )
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVoted ? "Remove vote" : "Upvote")
            .accessibilityValue("\(suggestion.votes) votes")
            .sensoryFeedback(.impact(weight: .medium), trigger: hapticTrigger)
            .animation(.snappy, value: isVoted)

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(suggestion.title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(MotionaryTheme.textPrimary)
                        .lineLimit(2)

                    Text(suggestion.description)
                        .font(.subheadline)
                        .foregroundStyle(MotionaryTheme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the full feedback")
            Spacer()
            VStack(alignment: .trailing) {
                if isOwned {
                    Menu {
                        Button("Edit", systemImage: "pencil", action: onEdit)
                        DeleteMenuButton(action: onDelete)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.caption.weight(.semibold))
                            .squareHitbox()
                            .foregroundStyle(MotionaryTheme.textSecondary)
                    }
                }
                Spacer()
                if suggestion.resolvedStatus != .normal {
                    SuggestionStatusBadge(status: suggestion.resolvedStatus)
                }
            }
        }
        .padding(14)
        .motionaryGlass(cornerRadius: 20)
        .contextMenu {
            if isOwned {
                Button("Edit", systemImage: "pencil", action: onEdit)
                DeleteMenuButton(action: onDelete)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
struct SquareHitbox: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { width = geo.size.width }
                        .onChange(of: geo.size.width) { _, newValue in
                            width = newValue
                        }
                }
            }
            .frame(height: width)
            .contentShape(Rectangle())
    }
}

extension View {
    func squareHitbox() -> some View {
        modifier(SquareHitbox())
    }
}
