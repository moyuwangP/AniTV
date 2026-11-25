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
}

@MainActor
final class SearchStore: ObservableObject {
    @Published var searchTerm: String = ""
    @Published var selectedSort: BangumiSearchSort = .match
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
            self.searchExecutor = { keyword, sort, limit, offset in
                try await service.searchSubjects(
                    keyword: keyword,
                    sort: sort,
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

    var activeSuggestionStrings: [String] {
        trimmedQuery.isEmpty ? Array(history.prefix(10)) : suggestions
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
            resetToHistoryState()
            Task {
                await loadHistory(database: database)
            }
            return
        }

        runSearch(
            keyword: normalized,
            sort: selectedSort,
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

        let targetKey = SearchCacheKey(keyword: normalized, sort: selectedSort)
        if (activeCacheKey != targetKey || errorMessage != nil) && inFlightKey != targetKey {
            runSearch(
                keyword: normalized,
                sort: selectedSort,
                debounceMilliseconds: 0,
                bypassCache: false,
                preserveSuggestions: true
            )
        }
    }

    func selectSort(_ sort: BangumiSearchSort) {
        guard sort != selectedSort else { return }
        selectedSort = sort

        let normalized = trimmedQuery
        guard !normalized.isEmpty else { return }

        runSearch(
            keyword: normalized,
            sort: sort,
            debounceMilliseconds: 0,
            bypassCache: false,
            preserveSuggestions: true
        )
    }

    func submitCurrentQuery(database: any DatabaseWriter) {
        let normalized = trimmedQuery
        guard !normalized.isEmpty else { return }

        Task {
            await recordHistory(normalized, database: database)
        }

        let targetKey = SearchCacheKey(keyword: normalized, sort: selectedSort)
        if activeCacheKey != targetKey || errorMessage != nil || isLoading {
            runSearch(
                keyword: normalized,
                sort: selectedSort,
                debounceMilliseconds: 0,
                bypassCache: false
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
        let normalized = trimmedQuery
        guard !normalized.isEmpty else { return }

        runSearch(
            keyword: normalized,
            sort: selectedSort,
            debounceMilliseconds: 0,
            bypassCache: true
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
        let normalized = trimmedQuery
        guard !normalized.isEmpty else { return }

        let generation = searchGeneration
        let sort = selectedSort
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
        debounceMilliseconds: Int,
        bypassCache: Bool,
        preserveSuggestions: Bool = false
    ) {
        searchTask?.cancel()
        loadMoreTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        let cacheKey = SearchCacheKey(keyword: keyword, sort: sort)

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
        if !preserveSuggestions {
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

private struct SearchResultsScrollContent: View {
    @ObservedObject var store: SearchStore
    let database: any DatabaseWriter
    let availableWidth: CGFloat
    let isGridKeyboardLayout: Bool
    let openAnimeDetail: (Int) -> Void

    @FocusState private var focusedItemID: Int?
    @FocusState private var focusedSuggestion: String?

    private let posterWidth: CGFloat = 258
    private let minimumColumnSpacing: CGFloat = 36
    private let rowSpacing: CGFloat = 36

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                suggestionsBar
                controlBar

                if store.trimmedQuery.isEmpty {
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
        HStack {
            sortPillMenu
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
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.arrow.down")
                Text("排序：\(store.selectedSort.displayTitle)")
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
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
                Text("正在搜索“\(store.trimmedQuery)”")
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
            ContentUnavailableView.search(text: store.trimmedQuery)
                .frame(maxWidth: .infinity)
                .padding(.top, 100)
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
            HomePosterCard(item: item) {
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
