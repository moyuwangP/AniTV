//
//  SearchView.swift
//  AniTV
//
//  Created by Codex on 2026/11/25.
//

import SwiftUI
import Combine
import SQLiteData
import UIKit

private struct SearchCacheKey: Hashable {
    let keyword: String
    let sort: BangumiSearchSort
    let dateFilter: SearchDateFilter?
    let tags: [String]
    let nsfw: Bool?
}

@MainActor
final class SearchStore: ObservableObject {
    @Published var searchTerm: String = ""
    @Published var selectedSort: BangumiSearchSort = .match
    @Published private(set) var selectedDateFilter: SearchDateFilter? = nil
    @Published private(set) var selectedTags: Set<String> = []
    @Published private(set) var nsfwMode: NSFWDisplayMode = .off
    @Published private(set) var history: [String] = []
    @Published private(set) var suggestions: [String] = []
    @Published private(set) var isShowingHistorySuggestions: Bool = true
    @Published private(set) var results: [HomePosterItem] = []
    @Published private(set) var totalCount: Int = 0
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var errorMessage: String? = nil

    typealias SearchExecutor = @Sendable (
        _ keyword: String,
        _ sort: BangumiSearchSort,
        _ dateFilter: SearchDateFilter?,
        _ tags: [String],
        _ nsfw: Bool?,
        _ limit: Int,
        _ offset: Int
    ) async throws -> SearchSubjectsPage

    private let searchExecutor: SearchExecutor
    private let defaultDebounceMilliseconds: Int
    private let pageSize = 20
    private let maxCachedQueries = 20

    init(
        searchExecutor: SearchExecutor? = nil,
        defaultDebounceMilliseconds: Int = 500
    ) {
        if let searchExecutor {
            self.searchExecutor = searchExecutor
        } else {
            let service = SearchService()
            self.searchExecutor = { keyword, sort, dateFilter, tags, nsfw, limit, offset in
                try await service.searchSubjects(
                    keyword: keyword,
                    sort: sort,
                    dateFilter: dateFilter,
                    tags: tags,
                    nsfw: nsfw,
                    limit: limit,
                    offset: offset
                )
            }
        }
        self.defaultDebounceMilliseconds = defaultDebounceMilliseconds
    }

    private var nextAPIOffset = 0
    private var canLoadMore = false
    private var searchGeneration = 0
    private var searchTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?
    private var activeCacheKey: SearchCacheKey?
    private var inFlightKey: SearchCacheKey?
    private var suppressNextQueryChangeFor: String?
    private var firstPageCache: [SearchCacheKey: SearchSubjectsPage] = [:]
    private var cacheOrder: [SearchCacheKey] = []

    var trimmedQuery: String {
        SearchService.normalizeKeyword(searchTerm)
    }

    var sortedSelectedTags: [String] {
        selectedTags.sorted()
    }

    var effectiveNSFWFilter: Bool? {
        SearchTagGroup.effectiveNSFWFilter(mode: nsfwMode, tags: sortedSelectedTags)
    }

    var hasActiveFilters: Bool {
        selectedDateFilter != nil || !selectedTags.isEmpty
    }

    var hasActiveSearchCriteria: Bool {
        !trimmedQuery.isEmpty || hasActiveFilters
    }

    var availableTagGroups: [SearchTagGroup] {
        SearchTagGroup.availableGroups(for: nsfwMode)
    }

    var activeSuggestionStrings: [String] {
        trimmedQuery.isEmpty ? Array(history.prefix(10)) : suggestions
    }

    func selectedTagCount(in group: SearchTagGroup) -> Int {
        group.tags.reduce(0) { count, tag in
            count + (selectedTags.contains(tag) ? 1 : 0)
        }
    }

    func loadHistoryIfNeeded(database: any DatabaseWriter) async {
        await loadHistory(database: database)
    }

    func loadHistory(database: any DatabaseWriter) async {
        do {
            history = try await AniTVDatabase.fetchSearchHistory(in: database)
        } catch {
            print("[SearchStore] Failed to fetch search history: \(error)")
        }
    }

    func loadNSFWMode(database: any DatabaseWriter) async {
        do {
            let profile = try await AniTVDatabase.currentUserProfile(in: database)
            guard profile?.isAuthenticated == true else {
                applyNSFWMode(.off)
                return
            }
            let mode = try await AniTVDatabase.nsfwDisplayMode(in: database)
            applyNSFWMode(mode)
        } catch {
            print("[SearchStore] Failed to fetch NSFW mode: \(error)")
        }
    }

    func applyNSFWMode(_ mode: NSFWDisplayMode) {
        let previousEffectiveNSFW = effectiveNSFWFilter
        let previousTags = sortedSelectedTags
        nsfwMode = mode

        if mode != .on {
            selectedTags.remove(SearchTagGroup.r18Tag)
        }

        let currentTags = sortedSelectedTags
        let currentEffectiveNSFW = effectiveNSFWFilter
        guard previousEffectiveNSFW != currentEffectiveNSFW || previousTags != currentTags else {
            return
        }

        if hasActiveSearchCriteria {
            runSearch(
                keyword: trimmedQuery,
                sort: selectedSort,
                dateFilter: selectedDateFilter,
                tags: currentTags,
                nsfw: currentEffectiveNSFW,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: true
            )
        } else {
            resetToHistoryState()
        }
    }

    func clearSuppressedQueryChange() {
        suppressNextQueryChangeFor = nil
    }

    func handleQueryChanged(_ newValue: String, database: any DatabaseWriter) {
        if suppressNextQueryChangeFor == newValue {
            suppressNextQueryChangeFor = nil
            return
        }
        suppressNextQueryChangeFor = nil

        let normalized = SearchService.normalizeKeyword(newValue)
        guard !normalized.isEmpty else {
            if hasActiveFilters {
                suggestions = []
                isShowingHistorySuggestions = true
                Task {
                    await loadHistory(database: database)
                }
                runSearch(
                    keyword: "",
                    sort: selectedSort,
                    dateFilter: selectedDateFilter,
                    tags: sortedSelectedTags,
                    nsfw: effectiveNSFWFilter,
                    debounceMilliseconds: 0,
                    bypassCache: false,
                    preserveSuggestions: true
                )
            } else {
                resetToHistoryState()
                Task {
                    await loadHistory(database: database)
                }
            }
            return
        }

        runSearch(
            keyword: normalized,
            sort: selectedSort,
            dateFilter: selectedDateFilter,
            tags: sortedSelectedTags,
            nsfw: effectiveNSFWFilter,
            debounceMilliseconds: defaultDebounceMilliseconds,
            bypassCache: false,
            preserveSuggestions: false
        )
    }

    func handleSuggestionSelected(_ rawValue: String, database: any DatabaseWriter) {
        let normalized = SearchService.normalizeKeyword(rawValue)
        guard !normalized.isEmpty else { return }

        if trimmedQuery.isEmpty || suggestions.isEmpty {
            suggestions = Array(history.prefix(10))
            isShowingHistorySuggestions = true
        }

        if searchTerm != rawValue {
            suppressNextQueryChangeFor = rawValue
            searchTerm = rawValue
        }

        Task {
            await recordHistory(normalized, database: database)
        }

        let targetKey = currentCacheKey(keyword: normalized, sort: selectedSort)
        if (activeCacheKey != targetKey || errorMessage != nil) && inFlightKey != targetKey {
            runSearch(
                keyword: normalized,
                sort: selectedSort,
                dateFilter: selectedDateFilter,
                tags: sortedSelectedTags,
                nsfw: effectiveNSFWFilter,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: true
            )
        }
    }

    func selectSort(_ sort: BangumiSearchSort) {
        guard sort != selectedSort else { return }
        selectedSort = sort

        guard hasActiveSearchCriteria else { return }

        runSearch(
            keyword: trimmedQuery,
            sort: sort,
            dateFilter: selectedDateFilter,
            tags: sortedSelectedTags,
            nsfw: effectiveNSFWFilter,
            debounceMilliseconds: 0,
            bypassCache: false,
            preserveSuggestions: true
        )
    }

    func selectDateFilter(_ filter: SearchDateFilter?) {
        guard filter != selectedDateFilter else { return }
        selectedDateFilter = filter

        if hasActiveSearchCriteria {
            runSearch(
                keyword: trimmedQuery,
                sort: selectedSort,
                dateFilter: filter,
                tags: sortedSelectedTags,
                nsfw: effectiveNSFWFilter,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: true
            )
        } else {
            resetToHistoryState()
        }
    }

    func toggleTag(_ tag: String) {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed == SearchTagGroup.r18Tag && nsfwMode != .on {
            return
        }

        if selectedTags.contains(trimmed) {
            selectedTags.remove(trimmed)
        } else {
            selectedTags.insert(trimmed)
        }

        if hasActiveSearchCriteria {
            runSearch(
                keyword: trimmedQuery,
                sort: selectedSort,
                dateFilter: selectedDateFilter,
                tags: sortedSelectedTags,
                nsfw: effectiveNSFWFilter,
                debounceMilliseconds: min(defaultDebounceMilliseconds, 250),
                bypassCache: false,
                preserveSuggestions: true
            )
        } else {
            resetToHistoryState()
        }
    }

    func clearTags() {
        guard !selectedTags.isEmpty else { return }
        selectedTags.removeAll()

        if hasActiveSearchCriteria {
            runSearch(
                keyword: trimmedQuery,
                sort: selectedSort,
                dateFilter: selectedDateFilter,
                tags: [],
                nsfw: effectiveNSFWFilter,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: true
            )
        } else {
            resetToHistoryState()
        }
    }

    func submitCurrentQuery(database: any DatabaseWriter) {
        let normalized = trimmedQuery
        if !normalized.isEmpty {
            Task {
                await recordHistory(normalized, database: database)
            }
        }

        guard hasActiveSearchCriteria else { return }

        let targetKey = currentCacheKey(keyword: normalized, sort: selectedSort)
        if activeCacheKey != targetKey || errorMessage != nil || isLoading {
            runSearch(
                keyword: normalized,
                sort: selectedSort,
                dateFilter: selectedDateFilter,
                tags: sortedSelectedTags,
                nsfw: effectiveNSFWFilter,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: normalized.isEmpty
            )
        }
    }

    func recordCurrentQueryIfNeeded(database: any DatabaseWriter) {
        let normalized = trimmedQuery
        guard !normalized.isEmpty else { return }

        Task {
            await recordHistory(normalized, database: database)
        }
    }

    func retryCurrentSearch() {
        guard hasActiveSearchCriteria else { return }

        runSearch(
            keyword: trimmedQuery,
            sort: selectedSort,
            dateFilter: selectedDateFilter,
            tags: sortedSelectedTags,
            nsfw: effectiveNSFWFilter,
            debounceMilliseconds: 0,
            bypassCache: true,
            preserveSuggestions: trimmedQuery.isEmpty
        )
    }

    func loadMoreIfNeeded(currentItem: HomePosterItem) {
        guard currentItem.id == results.last?.id else { return }
        guard canLoadMore, !isLoading, !isLoadingMore else { return }
        loadNextPage()
    }

    func loadMoreIfNeeded(focusedItemID: Int?, prefetchCount: Int) {
        guard let focusedItemID else { return }
        guard canLoadMore, !isLoading, !isLoadingMore else { return }
        guard let index = results.firstIndex(where: { $0.id == focusedItemID }) else { return }
        guard index >= max(0, results.count - max(1, prefetchCount)) else { return }
        loadNextPage()
    }

    private func loadNextPage() {
        guard hasActiveSearchCriteria else { return }

        let normalized = trimmedQuery
        let generation = searchGeneration
        let sort = selectedSort
        let dateFilter = selectedDateFilter
        let tags = sortedSelectedTags
        let nsfw = effectiveNSFWFilter
        let offset = nextAPIOffset

        isLoadingMore = true
        loadMoreTask?.cancel()
        loadMoreTask = Task {
            defer {
                if generation == searchGeneration {
                    isLoadingMore = false
                }
            }

            do {
                let page = try await searchExecutor(
                    normalized,
                    sort,
                    dateFilter,
                    tags,
                    nsfw,
                    pageSize,
                    offset
                )
                guard !Task.isCancelled, generation == searchGeneration else { return }

                appendUniqueResults(page.items)
                nextAPIOffset += page.receivedCount
                totalCount = max(totalCount, page.total)
                canLoadMore = page.receivedCount == pageSize && nextAPIOffset < totalCount
            } catch is CancellationError {
                return
            } catch {
                guard generation == searchGeneration else { return }
                print("[SearchStore] Failed to load more search results: \(error)")
                canLoadMore = false
            }
        }
    }

    private func currentCacheKey(keyword: String, sort: BangumiSearchSort) -> SearchCacheKey {
        SearchCacheKey(
            keyword: keyword,
            sort: sort,
            dateFilter: selectedDateFilter,
            tags: sortedSelectedTags,
            nsfw: effectiveNSFWFilter
        )
    }

    private func resetToHistoryState() {
        searchTask?.cancel()
        loadMoreTask?.cancel()
        searchGeneration += 1
        activeCacheKey = nil
        inFlightKey = nil
        suppressNextQueryChangeFor = nil
        suggestions = []
        isShowingHistorySuggestions = true
        results = []
        totalCount = 0
        nextAPIOffset = 0
        canLoadMore = false
        isLoading = false
        isLoadingMore = false
        errorMessage = nil
    }

    private func runSearch(
        keyword: String,
        sort: BangumiSearchSort,
        dateFilter: SearchDateFilter?,
        tags: [String],
        nsfw: Bool?,
        debounceMilliseconds: Int,
        bypassCache: Bool,
        preserveSuggestions: Bool = false
    ) {
        searchTask?.cancel()
        loadMoreTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        let cacheKey = SearchCacheKey(
            keyword: keyword,
            sort: sort,
            dateFilter: dateFilter,
            tags: tags,
            nsfw: nsfw
        )

        if !bypassCache, let cached = firstPageCache[cacheKey] {
            inFlightKey = nil
            applyFirstPage(
                cached,
                for: cacheKey,
                preserveSuggestions: preserveSuggestions
            )
            return
        }

        inFlightKey = cacheKey
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        canLoadMore = false
        nextAPIOffset = 0

        if activeCacheKey != cacheKey {
            results = []
            totalCount = 0
        }

        searchTask = Task {
            if debounceMilliseconds > 0 {
                do {
                    try await Task.sleep(for: .milliseconds(debounceMilliseconds))
                } catch {
                    return
                }
            }

            guard !Task.isCancelled, generation == searchGeneration else { return }

            do {
                let page = try await searchExecutor(
                    keyword,
                    sort,
                    dateFilter,
                    tags,
                    nsfw,
                    pageSize,
                    0
                )
                guard !Task.isCancelled, generation == searchGeneration else { return }

                inFlightKey = nil
                storeInCache(page, for: cacheKey)
                applyFirstPage(
                    page,
                    for: cacheKey,
                    preserveSuggestions: preserveSuggestions
                )
            } catch is CancellationError {
                return
            } catch {
                guard generation == searchGeneration else { return }
                print("[SearchStore] Search failed for '\(keyword)': \(error)")
                inFlightKey = nil
                isLoading = false
                results = []
                totalCount = 0
                errorMessage = error.localizedDescription
            }
        }
    }

    private func applyFirstPage(
        _ page: SearchSubjectsPage,
        for cacheKey: SearchCacheKey,
        preserveSuggestions: Bool
    ) {
        activeCacheKey = cacheKey
        results = page.items
        if !preserveSuggestions && !cacheKey.keyword.isEmpty {
            suggestions = page.suggestions
            isShowingHistorySuggestions = false
        }
        totalCount = page.total
        nextAPIOffset = page.receivedCount
        canLoadMore = page.receivedCount == pageSize && nextAPIOffset < page.total
        isLoading = false
        isLoadingMore = false
        errorMessage = nil
    }

    private func storeInCache(_ page: SearchSubjectsPage, for key: SearchCacheKey) {
        firstPageCache[key] = page
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)

        if cacheOrder.count > maxCachedQueries, let oldest = cacheOrder.first {
            cacheOrder.removeFirst()
            firstPageCache.removeValue(forKey: oldest)
        }
    }

    private func appendUniqueResults(_ newItems: [HomePosterItem]) {
        var existingIDs = Set(results.map(\.id))
        for item in newItems where existingIDs.insert(item.id).inserted {
            results.append(item)
        }
    }

    private func recordHistory(_ keyword: String, database: any DatabaseWriter) async {
        do {
            try await AniTVDatabase.recordSearchHistory(keyword, in: database)
            await loadHistory(database: database)
        } catch {
            print("[SearchStore] Failed to record search history: \(error)")
        }
    }
}

private struct SearchResultsClipShape: Shape {
    let topOverflow: CGFloat
    let horizontalOverflow: CGFloat
    let bottomOverflow: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(
            CGRect(
                x: rect.minX - horizontalOverflow,
                y: rect.minY - topOverflow,
                width: rect.width + horizontalOverflow * 2,
                height: rect.height + topOverflow + bottomOverflow
            )
        )
    }
}

private enum SearchKeyboardLayout: Equatable {
    case grid
    case linear
}

struct SearchView: View {
    @Binding var columnVisibility: NavigationSplitViewVisibility
    let openAnimeDetail: (Int) -> Void

    @Dependency(\.defaultDatabase) private var database
    @StateObject private var store = SearchStore()
    @State private var keyboardLayout: SearchKeyboardLayout = .grid
    @State private var linearAvailableWidth: CGFloat = 1760

    init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = .constant(.detailOnly),
        openAnimeDetail: @escaping (Int) -> Void
    ) {
        self._columnVisibility = columnVisibility
        self.openAnimeDetail = openAnimeDetail
    }

    var body: some View {
        Group {
            if keyboardLayout == .grid {
                GridSearchContainerRepresentable(
                    store: store,
                    database: database,
                    openAnimeDetail: openAnimeDetail,
                    onLayoutDetected: updateKeyboardLayout
                )
                .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
                .padding(.top, 36)
            } else {
                NavigationStack {
                    SearchResultsScrollContent(
                        store: store,
                        database: database,
                        availableWidth: linearAvailableWidth,
                        isGridKeyboardLayout: false,
                        openAnimeDetail: openAnimeDetail
                    )
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        guard frame.width > 0 else { return }
                        let isGrid = frame.minX > 250 && frame.width < 1450
                        if isGrid {
                            updateKeyboardLayout(.grid, width: frame.width)
                        } else if abs(linearAvailableWidth - frame.width) > 0.5 {
                            linearAvailableWidth = frame.width
                        }
                    }
                    .searchable(text: $store.searchTerm, prompt: "搜索番剧名称、关键词或 BGM ID")
                    .onSubmit(of: .search) {
                        store.submitCurrentQuery(database: database)
                    }
                    .onChange(of: store.searchTerm) { _, newValue in
                        store.handleQueryChanged(newValue, database: database)
                    }
                }
                .padding(.top, 36)
            }
        }
        .task {
            await store.loadHistoryIfNeeded(database: database)
            await store.loadNSFWMode(database: database)
        }
        .onAppear {
            Task {
                await store.loadNSFWMode(database: database)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .nsfwDisplayModeDidChange)) { notification in
            if let mode = notification.object as? NSFWDisplayMode {
                store.applyNSFWMode(mode)
            } else {
                Task {
                    await store.loadNSFWMode(database: database)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userProfileDidChange)) { _ in
            Task {
                await store.loadNSFWMode(database: database)
            }
        }
    }

    private func updateKeyboardLayout(_ detected: SearchKeyboardLayout, width: CGFloat) {
        if detected == .linear, width > 0, abs(linearAvailableWidth - width) > 0.5 {
            DispatchQueue.main.async {
                linearAvailableWidth = width
            }
        }
        guard detected != keyboardLayout else { return }
        DispatchQueue.main.async {
            keyboardLayout = detected
        }
    }
}

private struct GridSearchContainerRepresentable: UIViewControllerRepresentable {
    let store: SearchStore
    let database: any DatabaseWriter
    let openAnimeDetail: (Int) -> Void
    let onLayoutDetected: (SearchKeyboardLayout, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UISearchContainerViewController {
        let resultsView = GridSearchResultsWrapper(
            store: store,
            database: database,
            openAnimeDetail: openAnimeDetail,
            onLayoutDetected: onLayoutDetected
        )
        let resultsVC = UIHostingController(rootView: resultsView)
        resultsVC.view.backgroundColor = .clear
        resultsVC.view.clipsToBounds = false

        let searchController = UISearchController(searchResultsController: resultsVC)
        searchController.searchResultsUpdater = context.coordinator
        searchController.searchBar.delegate = context.coordinator
        searchController.searchBar.placeholder = "搜索番剧名称、关键词或 BGM ID"
        searchController.searchBar.text = store.searchTerm
        searchController.hidesNavigationBarDuringPresentation = false
        searchController.automaticallyShowsCancelButton = false
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.view.backgroundColor = .clear

        let container = UISearchContainerViewController(searchController: searchController)
        container.view.backgroundColor = .clear

        context.coordinator.attach(
            searchController: searchController,
            store: store,
            database: database
        )
        return container
    }

    func updateUIViewController(_ uiViewController: UISearchContainerViewController, context: Context) {
        context.coordinator.database = database
    }

    @MainActor
    final class Coordinator: NSObject, UISearchResultsUpdating, UISearchBarDelegate {
        weak var searchController: UISearchController?
        weak var store: SearchStore?
        var database: (any DatabaseWriter)?

        private var cancellables: Set<AnyCancellable> = []

        func attach(
            searchController: UISearchController,
            store: SearchStore,
            database: any DatabaseWriter
        ) {
            self.searchController = searchController
            self.store = store
            self.database = database
            cancellables.removeAll()

            store.$searchTerm
                .receive(on: RunLoop.main)
                .sink { [weak searchController, weak store] newValue in
                    guard let searchController else { return }
                    if searchController.searchBar.text != newValue {
                        searchController.searchBar.text = newValue
                        store?.clearSuppressedQueryChange()
                    }
                }
                .store(in: &cancellables)
        }

        func updateSearchResults(for searchController: UISearchController) {
            guard let store, let database else { return }
            let text = searchController.searchBar.text ?? ""
            if store.searchTerm != text {
                store.searchTerm = text
                store.handleQueryChanged(text, database: database)
            }
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            guard let store, let database else { return }
            store.submitCurrentQuery(database: database)
        }
    }
}

private struct GridSearchResultsWrapper: View {
    let store: SearchStore
    let database: any DatabaseWriter
    let openAnimeDetail: (Int) -> Void
    let onLayoutDetected: (SearchKeyboardLayout, CGFloat) -> Void

    var body: some View {
        GeometryReader { proxy in
            let isGrid = proxy.frame(in: .global).minX > 250 && proxy.size.width < 1450

            SearchResultsScrollContent(
                store: store,
                database: database,
                availableWidth: proxy.size.width,
                isGridKeyboardLayout: isGrid,
                openAnimeDetail: openAnimeDetail
            )
            .onAppear {
                if proxy.size.width > 0 {
                    onLayoutDetected(isGrid ? .grid : .linear, proxy.size.width)
                }
            }
            .onChange(of: isGrid) { _, newValue in
                if proxy.size.width > 0 {
                    onLayoutDetected(newValue ? .grid : .linear, proxy.size.width)
                }
            }
        }
    }
}

private struct GridTopClipModifier: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.clipShape(
                SearchResultsClipShape(
                    topOverflow: 0,
                    horizontalOverflow: 60,
                    bottomOverflow: 60
                )
            )
        } else {
            content
        }
    }
}

private enum SearchControlPill: Hashable {
    case sort
    case date
    case tag
}

private struct OptionalMonospacedDigitModifier: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.monospacedDigit()
        } else {
            content
        }
    }
}

private struct SearchResultsScrollContent: View {
    @ObservedObject var store: SearchStore
    let database: any DatabaseWriter
    let availableWidth: CGFloat
    let isGridKeyboardLayout: Bool
    let openAnimeDetail: (Int) -> Void

    @FocusState private var focusedItemID: Int?
    @FocusState private var focusedSuggestion: String?
    @FocusState private var focusedControlPill: SearchControlPill?

    private let availableDateYearOptions = SearchDateFilter.availableYearOptions()
    private let posterWidth: CGFloat = 258
    private let minimumColumnSpacing: CGFloat = 36
    private let rowSpacing: CGFloat = 36

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                suggestionsBar
                controlBar

                if !store.hasActiveSearchCriteria {
                    emptyQuerySection
                } else {
                    searchResultsSection(availableWidth: availableWidth)
                }
            }
            .frame(width: availableWidth, alignment: .leading)
            .padding(.top, 24)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .modifier(GridTopClipModifier(enabled: isGridKeyboardLayout))
        .onChange(of: focusedItemID) { _, newValue in
            guard !isGridKeyboardLayout else { return }
            store.loadMoreIfNeeded(
                focusedItemID: newValue,
                prefetchCount: columnCount(for: availableWidth) * 2
            )
        }
    }

    // MARK: - Horizontal Suggestions / History Pills

    @ViewBuilder
    private var suggestionsBar: some View {
        let items = store.activeSuggestionStrings
        if !items.isEmpty {
            let isHistory = store.isShowingHistorySuggestions
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(items, id: \.self) { suggestion in
                        let isSelected = !store.trimmedQuery.isEmpty && suggestion == store.trimmedQuery
                        let isFocused = focusedSuggestion == suggestion
                        Button {
                            store.handleSuggestionSelected(suggestion, database: database)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isHistory ? "clock" : "magnifyingglass")
                                    .font(.caption.weight(.semibold))
                                Text(suggestion)
                                    .lineLimit(1)
                            }
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(isSelected && !isFocused ? .accentColor : nil)
                        .focused($focusedSuggestion, equals: suggestion)
                    }
                }
                .padding(.vertical, 8)
            }
            .scrollClipDisabled()
            .focusSection()
        }
    }

    // MARK: - Top Pill Control Row

    private var controlBar: some View {
        HStack(spacing: 16) {
            sortPillMenu
            dateFilterPillMenu
            tagFilterPillMenu
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .focusSection()
    }

    private var sortPillMenu: some View {
        Menu {
            Picker("排序方式", selection: Binding(
                get: { store.selectedSort },
                set: { store.selectSort($0) }
            )) {
                ForEach(BangumiSearchSort.allCases) { sort in
                    Text(sort.displayTitle).tag(sort)
                }
            }
        } label: {
            fixedWidthPillLabel(
                systemImage: "arrow.up.arrow.down",
                text: "排序：\(store.selectedSort.displayTitle)",
                referenceTexts: BangumiSearchSort.allCases.map { "排序：\($0.displayTitle)" },
                textAlignment: .leading
            )
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .focused($focusedControlPill, equals: .sort)
        .accessibilityIdentifier("search_sort_pill")
    }

    private var dateFilterPillMenu: some View {
        let isActive = store.selectedDateFilter != nil
        let isFocused = focusedControlPill == .date

        return Menu {
            Button {
                store.selectDateFilter(nil)
            } label: {
                menuCheckmarkLabel("不限", isSelected: store.selectedDateFilter == nil)
            }

            Divider()

            ForEach(availableDateYearOptions) { yearOption in
                Menu {
                    let wholeYearFilter = SearchDateFilter(year: yearOption.year, quarter: nil)
                    Button {
                        store.selectDateFilter(wholeYearFilter)
                    } label: {
                        menuCheckmarkLabel("全部", isSelected: store.selectedDateFilter == wholeYearFilter)
                    }

                    Divider()

                    ForEach(yearOption.quarters) { quarter in
                        let quarterFilter = SearchDateFilter(year: yearOption.year, quarter: quarter)
                        Button {
                            store.selectDateFilter(quarterFilter)
                        } label: {
                            menuCheckmarkLabel(
                                quarter.menuTitle,
                                isSelected: store.selectedDateFilter == quarterFilter
                            )
                        }
                    }
                } label: {
                    menuCheckmarkLabel(
                        String(yearOption.year),
                        isSelected: store.selectedDateFilter?.year == yearOption.year
                    )
                }
            }
        } label: {
            fixedWidthPillLabel(
                systemImage: "calendar",
                text: store.selectedDateFilter?.displayTitle ?? "日期",
                referenceTexts: ["日期", "8888 Q4"],
                textAlignment: .center,
                monospacedDigits: true
            )
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(isActive && !isFocused ? .accentColor : nil)
        .focused($focusedControlPill, equals: .date)
        .accessibilityIdentifier("search_date_pill")
    }

    private var tagFilterPillMenu: some View {
        let isActive = !store.selectedTags.isEmpty
        let isFocused = focusedControlPill == .tag

        return Menu {
            Button {
                store.clearTags()
            } label: {
                menuCheckmarkLabel("不限", isSelected: store.selectedTags.isEmpty)
            }

            Divider()

            ForEach(store.availableTagGroups) { group in
                let selectedCount = store.selectedTagCount(in: group)
                let groupTitle = selectedCount > 0
                    ? "\(group.displayTitle) (\(selectedCount))"
                    : group.displayTitle

                Menu {
                    ForEach(group.tags, id: \.self) { tag in
                        Button {
                            store.toggleTag(tag)
                        } label: {
                            menuCheckmarkLabel(tag, isSelected: store.selectedTags.contains(tag))
                        }
                        .menuActionDismissBehavior(.disabled)
                    }
                } label: {
                    menuCheckmarkLabel(groupTitle, isSelected: selectedCount > 0)
                }
            }
        } label: {
            fixedWidthPillLabel(
                systemImage: "tag",
                text: store.selectedTags.isEmpty ? "标签" : "\(store.selectedTags.count)",
                referenceTexts: ["标签", "99"],
                textAlignment: .center,
                monospacedDigits: true
            )
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(isActive && !isFocused ? .accentColor : nil)
        .focused($focusedControlPill, equals: .tag)
        .accessibilityIdentifier("search_tag_pill")
    }

    private func fixedWidthPillLabel(
        systemImage: String,
        text: String,
        referenceTexts: [String],
        textAlignment: Alignment,
        monospacedDigits: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)

            ZStack(alignment: textAlignment) {
                ForEach(referenceTexts, id: \.self) { reference in
                    Text(reference)
                        .lineLimit(1)
                        .hidden()
                }
                Text(text)
                    .lineLimit(1)
            }
            .modifier(OptionalMonospacedDigitModifier(enabled: monospacedDigits))

            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func menuCheckmarkLabel(_ title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    // MARK: - Empty Query State

    private var emptyQuerySection: some View {
        ContentUnavailableView(
            "搜索番剧",
            systemImage: "magnifyingglass"
        )
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }

    // MARK: - Search Results (Home Poster Grid)

    @ViewBuilder
    private func searchResultsSection(availableWidth: CGFloat) -> some View {
        if store.isLoading && store.results.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                Text(store.trimmedQuery.isEmpty ? "正在筛选番剧" : "正在搜索“\(store.trimmedQuery)”")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                posterGrid(
                    itemCount: 12,
                    availableWidth: availableWidth,
                    isSkeleton: true
                )
            }
        } else if let errorMessage = store.errorMessage, store.results.isEmpty {
            ContentUnavailableView {
                Label("搜索失败", systemImage: "exclamationmark.triangle")
            } description: {
                Text(errorMessage)
            } actions: {
                Button {
                    store.retryCurrentSearch()
                } label: {
                    Label("重试", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 100)
        } else if store.results.isEmpty {
            if store.trimmedQuery.isEmpty {
                ContentUnavailableView(
                    "没有符合条件的番剧",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
                .frame(maxWidth: .infinity)
                .padding(.top, 100)
            } else {
                ContentUnavailableView.search(text: store.trimmedQuery)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
            }
        } else {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("搜索结果")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)

                    Text("共 \(store.totalCount) 条")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                posterGrid(
                    itemCount: store.results.count + (store.isLoadingMore ? 1 : 0),
                    availableWidth: availableWidth,
                    isSkeleton: false
                )
            }
            .focusSection()
        }
    }

    @ViewBuilder
    private func posterGrid(
        itemCount: Int,
        availableWidth: CGFloat,
        isSkeleton: Bool
    ) -> some View {
        let columns = columnCount(for: availableWidth)
        let rows = Int(ceil(Double(itemCount) / Double(columns)))
        let spacing = columnSpacing(for: availableWidth, columnCount: columns)
        let width = contentWidth(for: availableWidth)

        if isGridKeyboardLayout {
            LazyVStack(alignment: .leading, spacing: rowSpacing) {
                posterGridRows(
                    rows: rows,
                    columns: columns,
                    spacing: spacing,
                    width: width,
                    isSkeleton: isSkeleton
                )
            }
        } else {
            VStack(alignment: .leading, spacing: rowSpacing) {
                posterGridRows(
                    rows: rows,
                    columns: columns,
                    spacing: spacing,
                    width: width,
                    isSkeleton: isSkeleton
                )
            }
        }
    }

    private func posterGridRows(
        rows: Int,
        columns: Int,
        spacing: CGFloat,
        width: CGFloat,
        isSkeleton: Bool
    ) -> some View {
        ForEach(0..<rows, id: \.self) { row in
            HStack(alignment: .top, spacing: spacing) {
                ForEach(0..<columns, id: \.self) { column in
                    let index = row * columns + column
                    gridCell(at: index, isSkeleton: isSkeleton)
                }
            }
            .frame(width: width, alignment: .leading)
        }
    }

    @ViewBuilder
    private func gridCell(at index: Int, isSkeleton: Bool) -> some View {
        if isSkeleton {
            HomePosterSkeletonCard()
        } else if store.results.indices.contains(index) {
            let item = store.results[index]
            HomePosterCard(
                item: item,
                shouldBlurNSFW: store.nsfwMode == .blur
            ) {
                store.recordCurrentQueryIfNeeded(database: database)
                openAnimeDetail(item.id)
            }
            .id(item.id)
            .focused($focusedItemID, equals: item.id)
            .onAppear {
                if isGridKeyboardLayout {
                    store.loadMoreIfNeeded(currentItem: item)
                }
            }
        } else if store.isLoadingMore && index == store.results.count {
            HomePosterSkeletonCard()
        }
    }

    private func contentWidth(for width: CGFloat) -> CGFloat {
        max(0, width)
    }

    private func columnCount(for width: CGFloat) -> Int {
        let usable = contentWidth(for: width)
        let perCard = posterWidth + minimumColumnSpacing
        guard perCard > 0 else { return 6 }
        let count = Int((usable + minimumColumnSpacing) / perCard)
        return max(1, min(6, count))
    }

    private func columnSpacing(for width: CGFloat, columnCount: Int) -> CGFloat {
        let usable = contentWidth(for: width)
        let posterTotalWidth = CGFloat(columnCount) * posterWidth
        let spacingSlotCount = max(columnCount - 1, 1)

        guard usable > posterTotalWidth else {
            return minimumColumnSpacing
        }

        return max(
            minimumColumnSpacing,
            (usable - posterTotalWidth) / CGFloat(spacingSlotCount)
        )
    }
}

#Preview {
    SearchView(openAnimeDetail: { _ in })
}
