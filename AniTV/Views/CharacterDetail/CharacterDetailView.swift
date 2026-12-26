//
//  CharacterDetailView.swift
//  AniTV
//
//  Created by Codex on 2026/12/26.
//

import SwiftUI

struct CharacterDetailView: View {
    let characterID: Int
    let openAnimeDetail: (Int) -> Void
    let openCharacterDetail: (Int) -> Void

    @State private var character: BgmCharacterDetailDTO?
    @State private var isInitialContentReady = false
    @State private var hasAppearedOnce = false
    @State private var loadErrorMessage: String?

    @State private var cachedAppearanceSections: [CharacterAppearanceSection] = []
    @State private var cachedRelations: [BgmCharacterRelationDTO] = []
    @State private var cachedRelationKeys: [String] = []
    @State private var cachedComments: [BgmCharacterCommentDTO] = []
    @State private var cachedCommentsTotal = 0
    @State private var cachedInfoLeft: [DetailInfoRowItem] = []
    @State private var cachedInfoRight: [DetailInfoRowItem] = []

    @State private var scrolledRelationKey: String?
    @State private var manualLeadingRelationKey: String?
    @State private var isRelationsTitleLifted = false
    @State private var revealedSpoilerRelationKeys: Set<String> = []

    @State private var isCommentsTitleLifted = false

    @State private var showingFullBio = false
    @State private var selectedCommentForSheet: BgmCharacterCommentDTO?
    @State private var showingAllCommentsSheet = false

    @FocusState private var isBioFocused: Bool
    @FocusState private var focusedAppearanceID: String?
    @FocusState private var focusedRelationKey: String?
    @FocusState private var focusedCommentID: CharacterCommentShelfItemID?
    @FocusState private var isFooterFocused: Bool
    @State private var lastFocusTarget: CharacterFocusTarget?
    @State private var focusRestoreTask: Task<Void, Never>?

    private enum CharacterCommentShelfItemID: Hashable {
        case comment(Int)
        case allComments
    }

    private enum CharacterFocusTarget: Equatable {
        case bio
        case appearance(String)
        case relation(String)
        case comment(CharacterCommentShelfItemID)
        case footer
    }

    private enum CharacterShelfKind: Equatable {
        case relations
        case comments
    }

    init(
        characterID: Int,
        openAnimeDetail: @escaping (Int) -> Void = { _ in },
        openCharacterDetail: @escaping (Int) -> Void = { _ in }
    ) {
        self.characterID = characterID
        self.openAnimeDetail = openAnimeDetail
        self.openCharacterDetail = openCharacterDetail
    }

    var body: some View {
        ZStack {
            if isInitialContentReady {
                if character == nil, let loadErrorMessage {
                    errorStateView(message: loadErrorMessage)
                        .transition(.opacity)
                } else {
                    contentView
                        .transition(.opacity)
                }
            } else {
                ProgressView()
                    .tint(.white)
                    .focusable()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .accessibilityIdentifier("character_loading_indicator")
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.38), value: isInitialContentReady)
        .onAppear {
            if !hasAppearedOnce {
                hasAppearedOnce = true
                if isInitialContentReady {
                    scheduleInitialFocus()
                }
            } else if isInitialContentReady {
                restoreFocusAfterReturn()
            }
        }
        .onDisappear {
            focusRestoreTask?.cancel()
        }
        .onChange(of: isBioFocused) { _, isFocused in
            if isFocused {
                lastFocusTarget = .bio
                dropShelfTitles()
            }
        }
        .onChange(of: isFooterFocused) { _, isFocused in
            if isFocused {
                lastFocusTarget = .footer
                dropShelfTitles()
            }
        }
        .onChange(of: focusedAppearanceID) { _, newID in
            guard let newID else { return }
            lastFocusTarget = .appearance(newID)
            dropShelfTitles()
        }
        .onChange(of: focusedRelationKey) { _, newKey in
            guard let newKey else { return }
            lastFocusTarget = .relation(newKey)
            dropShelfTitles(except: .relations)
            updateRelationsTitleLift(for: newKey)
        }
        .task(id: characterID) {
            await loadData()
        }
        .sheet(isPresented: $showingFullBio) {
            if let character {
                CharacterBioSheetView(character: character) {
                    showingFullBio = false
                }
            }
        }
        .sheet(item: $selectedCommentForSheet) { comment in
            CharacterCommentReaderSheet(comment: comment) {
                selectedCommentForSheet = nil
            }
        }
        .sheet(isPresented: $showingAllCommentsSheet) {
            CharacterAllCommentsSheet(
                comments: cachedComments,
                totalCount: effectiveCommentsTotal
            ) {
                showingAllCommentsSheet = false
            }
        }
    }

    private var effectiveCommentsTotal: Int {
        max(cachedCommentsTotal, cachedComments.count)
    }

    private var isAnyItemFocused: Bool {
        isBioFocused || focusedAppearanceID != nil || focusedRelationKey != nil || focusedCommentID != nil || isFooterFocused
    }

    private func errorStateView(message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)

            Text("角色信息加载失败")
                .font(.title2.bold())
                .foregroundStyle(.primary)

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
        }
        .padding(60)
        .focusable()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var contentView: some View {
        GeometryReader { screenProxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 44) {
                    if let character {
                        CharacterHeaderView(
                            character: character,
                            bioFocusBinding: $isBioFocused,
                            onOpenFullBio: { showingFullBio = true },
                            onMoveDown: { focusFirstLowerItemFromBio() }
                        )
                    }

                    ForEach(cachedAppearanceSections) { section in
                        CharacterAppearanceShelfView(
                            section: section,
                            focusedAppearanceID: $focusedAppearanceID,
                            availableWidth: max(960, screenProxy.size.width - 160),
                            onSelectAnime: openAnimeDetail
                        )
                    }

                    if !cachedRelations.isEmpty {
                        relationsSectionView(availableWidth: max(960, screenProxy.size.width - 160))
                    }

                    if !cachedComments.isEmpty {
                        commentsSectionView(screenWidth: screenProxy.size.width)
                    }

                    if !cachedInfoLeft.isEmpty || !cachedInfoRight.isEmpty {
                        CharacterFooterInfoView(
                            leftItems: cachedInfoLeft,
                            rightItems: cachedInfoRight,
                            footerFocusBinding: $isFooterFocused,
                            availableWidth: max(960, screenProxy.size.width - 120)
                        )
                        .padding(.top, 12)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .ignoresSafeArea()
    }

    private func relationsSectionView(availableWidth: CGFloat) -> some View {
        let trailingGuideWidth = CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
            itemCount: cachedRelations.count,
            itemWidth: 224,
            spacing: 50,
            availableWidth: availableWidth
        )

        return VStack(alignment: .leading, spacing: 6) {
            Text("关联角色")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 80)
                .offset(y: isRelationsTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isRelationsTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 50) {
                    ForEach(Array(cachedRelations.enumerated()), id: \.element.uniqueKey) { index, relation in
                        let isSpoilerHidden = relation.spoiler && !revealedSpoilerRelationKeys.contains(relation.uniqueKey)
                        let card = DetailCircularPersonCardView(
                            imageURL: relation.character.images?.preferredURL,
                            primaryText: relation.character.displayName,
                            secondaryText: relation.relation.cn.isEmpty ? nil : relation.relation.cn,
                            isFocused: focusedRelationKey == relation.uniqueKey,
                            isSpoiler: isSpoilerHidden,
                            action: {
                                if isSpoilerHidden {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        _ = revealedSpoilerRelationKeys.insert(relation.uniqueKey)
                                    }
                                } else {
                                    openCharacterDetail(relation.character.id)
                                }
                            }
                        )
                        .focused($focusedRelationKey, equals: relation.uniqueKey)

                        if index == cachedRelations.count - 1 && trailingGuideWidth > 0 {
                            HStack(alignment: .top, spacing: 0) {
                                card
                                Color.clear
                                    .frame(width: trailingGuideWidth, height: 224)
                            }
                            .focusSection()
                            .id(relation.uniqueKey)
                        } else {
                            card
                                .id(relation.uniqueKey)
                        }
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledRelationKey)
            .onChange(of: scrolledRelationKey) { _, newScrolledKey in
                guard let newScrolledKey else { return }
                manualLeadingRelationKey = newScrolledKey
                updateRelationsTitleLift(for: focusedRelationKey)
            }
        }
    }

    private func commentsSectionView(screenWidth: CGFloat) -> some View {
        let layout = CharacterDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: cachedComments,
            totalCount: effectiveCommentsTotal,
            availableWidth: max(960, screenWidth - 160),
            cardHeight: 230,
            spacing: 44
        )
        let firstCommentFocusID = layout.displayedComments.first.map { CharacterCommentShelfItemID.comment($0.id) }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("吐槽箱")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.primary)

                if effectiveCommentsTotal > 0 {
                    Text("\(effectiveCommentsTotal)条评价")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 80)
            .offset(y: isCommentsTitleLifted ? -16 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isCommentsTitleLifted)

            HStack(alignment: .top, spacing: 44) {
                ForEach(Array(layout.displayedComments.enumerated()), id: \.element.id) { index, item in
                    let card = CharacterCommentCardView(
                        comment: item,
                        cardWidth: layout.commentCardWidth,
                        cardHeight: 230,
                        accessibilityID: "character_comment_card_\(index)"
                    ) {
                        selectedCommentForSheet = item
                    }
                    .focused($focusedCommentID, equals: .comment(item.id))

                    if !layout.showsAllCommentsCard && index == layout.displayedComments.count - 1 {
                        HStack(alignment: .top, spacing: 0) {
                            card
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 230, maxHeight: 230)
                        }
                        .focusSection()
                    } else {
                        card
                    }
                }

                if layout.showsAllCommentsCard {
                    DetailAllCommentsCardView(
                        size: layout.allCommentsCardWidth,
                        accessibilityID: "character_comments_all_button"
                    ) {
                        showingAllCommentsSheet = true
                    }
                    .focused($focusedCommentID, equals: .allComments)
                }
            }
            .padding(.horizontal, 80)
            .padding(.top, 22)
            .padding(.bottom, 26)
            .onChange(of: focusedCommentID) { _, newID in
                if let newID {
                    lastFocusTarget = .comment(newID)
                    dropShelfTitles(except: .comments)
                }
                let shouldLift = (newID != nil && newID == firstCommentFocusID)
                if isCommentsTitleLifted != shouldLift {
                    isCommentsTitleLifted = shouldLift
                }
            }
        }
    }

    // MARK: - Data Loading

    private func loadData() async {
        let repository = BangumiRepository()
        var characterFetchError: String?
        await MainActor.run {
            self.revealedSpoilerRelationKeys.removeAll()
        }

        // 核心首屏门控：角色详情 + 动画出演列表并发拉取
        let detailTask = Task {
            do {
                let detail = try await repository.getCharacter(characterID: characterID)
                await MainActor.run {
                    self.character = detail
                    self.cachedCommentsTotal = detail.comment
                    let columns = CharacterDetailMetadataBuilder.buildInfoboxColumns(from: detail.infobox)
                    self.cachedInfoLeft = columns.left
                    self.cachedInfoRight = columns.right
                }
                return nil as String?
            } catch {
                print("[CharacterDetailView] Failed to load character \(characterID): \(error)")
                return error.localizedDescription
            }
        }

        let castsTask = Task {
            do {
                let fetchedCasts = try await repository.fetchAllCharacterAnimeCasts(characterID: characterID)
                let sections = CharacterDetailMetadataBuilder.prepareAppearanceSections(from: fetchedCasts)
                await MainActor.run {
                    self.cachedAppearanceSections = sections
                }
            } catch {
                print("[CharacterDetailView] Failed to load character casts for \(characterID): \(error)")
            }
        }

        // 次级栏目：关联角色与吐槽箱后台并发加载，不阻塞首屏淡入
        Task {
            do {
                let response = try await repository.getCharacterRelations(
                    characterID: characterID,
                    limit: 100,
                    offset: 0
                )
                let prepared = CharacterDetailMetadataBuilder.prepareRelations(response.data)
                await MainActor.run {
                    self.cachedRelations = prepared
                    self.cachedRelationKeys = prepared.map(\.uniqueKey)
                }
            } catch {
                print("[CharacterDetailView] Failed to load character relations for \(characterID): \(error)")
            }
        }

        Task {
            do {
                let fetchedComments = try await repository.getCharacterComments(characterID: characterID)
                let prepared = CharacterDetailMetadataBuilder.prepareComments(fetchedComments)
                await MainActor.run {
                    self.cachedComments = prepared
                }
            } catch {
                print("[CharacterDetailView] Failed to load character comments for \(characterID): \(error)")
            }
        }

        characterFetchError = await detailTask.value
        await castsTask.value

        await MainActor.run {
            self.loadErrorMessage = characterFetchError
            if !isInitialContentReady {
                withAnimation(.easeInOut(duration: 0.38)) {
                    isInitialContentReady = true
                }
                scheduleInitialFocus()
            }
        }
    }

    // MARK: - Shelf Title Lift Logic

    private func dropShelfTitles(except activeShelf: CharacterShelfKind? = nil) {
        if activeShelf != .relations, isRelationsTitleLifted {
            isRelationsTitleLifted = false
        }
        if activeShelf != .comments, isCommentsTitleLifted {
            isCommentsTitleLifted = false
        }
    }

    private func updateShelfTitleLift<ID: Equatable>(
        for focusedID: ID?,
        orderedIDs: [ID],
        scrolledID: ID?,
        manualLeadingID: inout ID?,
        isLifted: inout Bool
    ) {
        guard let focusedID,
              let newIndex = orderedIDs.firstIndex(of: focusedID) else {
            return
        }

        let effectiveLeadingID = manualLeadingID ?? scrolledID ?? orderedIDs.first
        let leadingIndex = effectiveLeadingID.flatMap { orderedIDs.firstIndex(of: $0) } ?? 0

        if newIndex <= leadingIndex {
            manualLeadingID = focusedID
            if !isLifted {
                isLifted = true
            }
        } else if isLifted {
            isLifted = false
        }
    }

    private func updateRelationsTitleLift(for relationKey: String?) {
        updateShelfTitleLift(
            for: relationKey,
            orderedIDs: cachedRelationKeys,
            scrolledID: scrolledRelationKey,
            manualLeadingID: &manualLeadingRelationKey,
            isLifted: &isRelationsTitleLifted
        )
    }

    // MARK: - Focus Management

    private func scheduleInitialFocus() {
        focusRestoreTask?.cancel()
        focusRestoreTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            focusInitialItem()
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, !isAnyItemFocused else { return }
            focusInitialItem()
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, !isAnyItemFocused else { return }
            focusInitialItem()
        }
    }

    private func restoreFocusAfterReturn() {
        focusRestoreTask?.cancel()
        focusRestoreTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            focusSavedTarget()
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, !isAnyItemFocused else { return }
            focusSavedTarget()
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, !isAnyItemFocused else { return }
            focusSavedTarget()
        }
    }

    private func focusFirstLowerItemFromBio() {
        if let firstItem = cachedAppearanceSections.first?.items.first {
            focusedAppearanceID = firstItem.id
        } else if let firstRelation = cachedRelations.first {
            focusedRelationKey = firstRelation.uniqueKey
        } else if let firstComment = cachedComments.first {
            focusedCommentID = .comment(firstComment.id)
        } else if !cachedInfoLeft.isEmpty || !cachedInfoRight.isEmpty {
            isFooterFocused = true
        }
    }

    private func focusInitialItem() {
        if let firstItem = cachedAppearanceSections.first?.items.first {
            focusedAppearanceID = firstItem.id
        } else if let firstRelation = cachedRelations.first {
            focusedRelationKey = firstRelation.uniqueKey
        } else if let firstComment = cachedComments.first {
            focusedCommentID = .comment(firstComment.id)
        } else if !cachedInfoLeft.isEmpty || !cachedInfoRight.isEmpty {
            isFooterFocused = true
        }
    }

    private func focusSavedTarget() {
        switch lastFocusTarget {
        case .bio:
            isBioFocused = true
        case .appearance(let id) where cachedAppearanceSections.contains(where: { $0.items.contains(where: { $0.id == id }) }):
            focusedAppearanceID = id
        case .relation(let key) where cachedRelations.contains(where: { $0.uniqueKey == key }):
            focusedRelationKey = key
        case .comment(let id):
            focusedCommentID = id
        case .footer:
            isFooterFocused = true
        default:
            focusInitialItem()
        }
    }
}

private struct CharacterAppearanceShelfView: View {
    let section: CharacterAppearanceSection
    let focusedAppearanceID: FocusState<String?>.Binding
    var availableWidth: CGFloat = 1760
    let onSelectAnime: (Int) -> Void

    @State private var scrolledItemID: String?
    @State private var manualLeadingItemID: String?
    @State private var isTitleLifted = false

    private var orderedIDs: [String] {
        section.items.map(\.id)
    }

    private var trailingGuideWidth: CGFloat {
        CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
            itemCount: section.items.count,
            itemWidth: 258,
            spacing: 40,
            availableWidth: availableWidth
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(section.title)
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 80)
                .offset(y: isTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 40) {
                    ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                        let card = CharacterAppearanceCardView(
                            item: item,
                            isFocused: focusedAppearanceID.wrappedValue == item.id,
                            accessibilityID: "character_cast_\(section.role.rawValue)_\(index)"
                        ) {
                            onSelectAnime(item.subjectID)
                        }
                        .focused(focusedAppearanceID, equals: item.id)

                        if index == section.items.count - 1 && trailingGuideWidth > 0 {
                            HStack(alignment: .top, spacing: 0) {
                                card
                                Color.clear
                                    .frame(width: trailingGuideWidth, height: 366)
                            }
                            .focusSection()
                            .id(item.id)
                        } else {
                            card
                                .id(item.id)
                        }
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledItemID)
            .onChange(of: scrolledItemID) { _, newScrolledID in
                guard let newScrolledID else { return }
                manualLeadingItemID = newScrolledID
                updateTitleLift(for: focusedAppearanceID.wrappedValue)
            }
            .onChange(of: focusedAppearanceID.wrappedValue) { _, newID in
                updateTitleLift(for: newID)
            }
        }
    }

    private func updateTitleLift(for itemID: String?) {
        guard let itemID,
              let newIndex = orderedIDs.firstIndex(of: itemID) else {
            if isTitleLifted {
                isTitleLifted = false
            }
            return
        }

        let effectiveLeadingID = manualLeadingItemID ?? scrolledItemID ?? orderedIDs.first
        let leadingIndex = effectiveLeadingID.flatMap { orderedIDs.firstIndex(of: $0) } ?? 0

        if newIndex <= leadingIndex {
            manualLeadingItemID = itemID
            if !isTitleLifted {
                isTitleLifted = true
            }
        } else if isTitleLifted {
            isTitleLifted = false
        }
    }
}

#Preview {
    CharacterDetailView(characterID: 3498)
}
