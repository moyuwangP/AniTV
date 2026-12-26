//
//  AnimeDetailView.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/13.
//

import SwiftUI
import UIKit
import Kingfisher
import SQLiteData

struct AnimeDetailView: View {
    let bgmId: Int
    let openAnimeDetail: (Int) -> Void
    let openCharacterDetail: (Int) -> Void
    let openEpisodeDetail: (EpisodeDetailRoute) -> Void
    let openEpisodePlayer: ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void
    let playerDismissRefreshToken: Int
    let detailStateRefreshToken: Int

    @Dependency(\.defaultDatabase) private var database
    @State private var showingFullInfo = false
    @State private var subject: SubjectDetailDTO?
    @State private var backdropURL: URL?
    @State private var episodeStills: [Int: URL] = [:]
    @State private var episodes: [BgmEpisodeInfo] = []
    @State private var isEpisodesLoading = true
    @State private var mapEntry: TmdbSubjectMapEntry?
    @State private var currentProfile: UserProfile?
    @State private var userEpisodeCollectionTypesByEpisodeID: [Int: Int] = [:]
    @State private var localResumeSecondsByEpisodeID: [Int: Int] = [:]
    @State private var subjectCollectionType: Int?
    @State private var didLoadSubjectCollectionState = false
    @State private var pendingResumePromptEpisode: BgmEpisodeInfo?
    @State private var pendingResumePromptSeconds = 0
    @State private var showingResumePrompt = false
    @State private var detailRefreshToken = 1
    @State private var shouldPromptMarkWatchingAfterPlayerExit = false
    @State private var showingMarkWatchingPrompt = false
    private let shelfPageSize = 20
    private let shelfPrefetchThreshold = 5
    @State private var shelfLoadGeneration: Int = 0
    @State private var relatedSubjects: [BgmRelatedSubjectDTO] = []
    @State private var relatedSubjectsCursor = BgmRelatedSubjectsCursor()
    @State private var hasMoreRelatedSubjects: Bool = false
    @State private var isLoadingMoreRelatedSubjects = false
    @State private var characters: [BgmRelatedCharacterDTO] = []
    @State private var charactersTotal: Int = 0
    @State private var charactersNextOffset: Int = 0
    @State private var hasMoreCharacters: Bool = false
    @State private var isLoadingMoreCharacters = false
    @State private var persons: [BgmRelatedPersonDTO] = []
    @State private var staffTotal: Int = 0
    @State private var staffNextOffset: Int = 0
    @State private var hasMoreStaff: Bool = false
    @State private var isLoadingMoreStaff = false
    @State private var comments: [BgmSubjectCommentDTO] = []
    @State private var commentsTotal: Int = 0
    @State private var commentsNextOffset: Int = 0
    @State private var hasMoreComments: Bool = false
    @State private var isLoadingMoreComments = false
    @State private var selectedCommentForSheet: BgmSubjectCommentDTO?
    @State private var showingAllCommentsSheet = false

    @FocusState private var focusedField: HeroFocusField?
    @FocusState private var focusedEpisodeID: Int?
    @FocusState private var focusedRelatedSubjectID: Int?
    @FocusState private var focusedCharacterID: Int?
    @FocusState private var focusedStaffKey: String?
    @FocusState private var focusedCommentID: CommentShelfItemID?
    @FocusState private var isFooterFocused: Bool
    @Namespace private var heroFocusNamespace
    @Namespace private var detailFocusNamespace

    @State private var scrolledEpisodeID: Int?
    @State private var manualLeadingEpisodeID: Int?
    @State private var isShelfTitleLifted: Bool = false

    @State private var scrolledRelatedSubjectID: Int?
    @State private var manualLeadingRelatedSubjectID: Int?
    @State private var isRelatedTitleLifted: Bool = false

    @State private var scrolledCharacterID: Int?
    @State private var manualLeadingCharacterID: Int?
    @State private var isCharactersTitleLifted: Bool = false

    @State private var scrolledStaffKey: String?
    @State private var manualLeadingStaffKey: String?
    @State private var isStaffTitleLifted: Bool = false

    @State private var isCommentsTitleLifted: Bool = false

    @State private var stage: DetailStage = .hero
    @State private var verticalScrollPosition = ScrollPosition(edge: .top)
    @State private var stageFocusTask: Task<Void, Never>?
    @State private var hasAppearedOnce = false
    @State private var isInitialContentReady = false
    @State private var didPerformInitialEpisodeScroll = false
    @State private var hasScrolledBelowEpisodes = false
    @State private var lastHeroFocusField: HeroFocusField = .playButton
    @State private var lastFocusedEpisodeID: Int?
    @State private var lastDetailFocusTarget: DetailFocusTarget?

    // 预计算缓存（避免焦点移动或动画期间在 body 重复解析与分配）
    @State private var cachedInfoItems: [DetailInfoRowItem] = []
    @State private var cachedTagGroups: [DetailTagGroupItem] = []
    @State private var cachedHeroCategoryLine: String = ""
    @State private var cachedHasNewEpisodeBadge: Bool = false
    @State private var cachedEpisodeIDs: [Int] = []
    @State private var cachedEpisodeTexts: [Int: EpisodeDisplayText] = [:]
    @State private var cachedWatchedEpisodeIDs: Set<Int> = []
    @State private var cachedHasWatchedRecord: Bool = false
    @State private var cachedAllEpisodesWatched: Bool = false
    @State private var cachedFirstUnwatchedEpisode: BgmEpisodeInfo? = nil
    @State private var cachedRelatedSubjectIDs: [Int] = []
    @State private var cachedDisplayedCharacters: [BgmRelatedCharacterDTO] = []
    @State private var cachedDisplayedCharacterIDs: [Int] = []
    @State private var cachedDisplayedPersons: [BgmRelatedPersonDTO] = []
    @State private var cachedDisplayedPersonKeys: [String] = []

    private struct EpisodeDisplayText: Equatable {
        let titleLine: String
        let synopsis: String
        let airdate: String
    }

    private var stageTransitionAnimation: Animation {
        .spring(response: 0.46, dampingFraction: 0.90)
    }

    private enum DetailStage: Equatable {
        case hero
        case detail
    }

    private enum HeroFocusField: Hashable {
        case playButton
        case collectionButton
        case infoButton
    }

    private enum CommentShelfItemID: Hashable {
        case comment(Int)
        case allComments
    }

    private enum DetailFocusTarget: Equatable {
        case episode(Int)
        case relatedSubject(Int)
        case character(Int)
        case staff(String)
        case comment(CommentShelfItemID)
        case footer
    }

    private enum DetailShelfKind {
        case episodes
        case related
        case characters
        case staff
        case comments
    }

    private var isBackdropTMDB: Bool {
        backdropURL?.host?.contains("tmdb.org") == true
    }

    init(
        bgmId: Int,
        playerDismissRefreshToken: Int = 0,
        detailStateRefreshToken: Int = 0,
        openAnimeDetail: @escaping (Int) -> Void = { _ in },
        openCharacterDetail: @escaping (Int) -> Void = { _ in },
        openEpisodeDetail: @escaping (EpisodeDetailRoute) -> Void = { _ in },
        openEpisodePlayer: @escaping ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void = { _, _, _, _ in }
    ) {
        self.bgmId = bgmId
        self.playerDismissRefreshToken = playerDismissRefreshToken
        self.detailStateRefreshToken = detailStateRefreshToken
        self.openAnimeDetail = openAnimeDetail
        self.openCharacterDetail = openCharacterDetail
        self.openEpisodeDetail = openEpisodeDetail
        self.openEpisodePlayer = openEpisodePlayer
    }

    var body: some View {
        ZStack {
            if isInitialContentReady {
                detailContentView
                    .transition(.opacity)
            } else {
                initialLoadingView
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.38), value: isInitialContentReady)
        .onAppear {
            AnimeDetailImageCache.configureIfNeeded()
            if !hasAppearedOnce {
                hasAppearedOnce = true
                stage = .hero
                hasScrolledBelowEpisodes = false
                verticalScrollPosition.scrollTo(y: 0)
                if isInitialContentReady {
                    focusedField = lastHeroFocusField
                }
            } else if isInitialContentReady {
                restoreFocusAfterReturn()
            }
        }
        .onDisappear {
            stageFocusTask?.cancel()
        }
        .onChange(of: focusedField) { _, newField in
            if let newField {
                lastHeroFocusField = newField
                dropShelfTitles()
            }
        }
        .onChange(of: isFooterFocused) { _, isFocused in
            if isFocused {
                hasScrolledBelowEpisodes = true
                lastDetailFocusTarget = .footer
                dropShelfTitles()
            }
        }
        .onChange(of: playerDismissRefreshToken) { _, refreshToken in
            guard refreshToken > 0 else { return }
            shouldPromptMarkWatchingAfterPlayerExit = true
            detailRefreshToken += 1
        }
        .onChange(of: detailStateRefreshToken) { _, refreshToken in
            guard refreshToken > 0 else { return }
            detailRefreshToken += 1
        }
        .task(id: detailRefreshToken) {
            await loadData()
        }
        .sheet(isPresented: $showingFullInfo) {
            DetailFullInfoSheetView(
                title: displayName,
                subtitle: originalTitle,
                bodyText: infoText
            ) {
                showingFullInfo = false
            }
        }
        .sheet(item: $selectedCommentForSheet) { comment in
            DetailCommentReaderSheet(comment: comment) {
                selectedCommentForSheet = nil
            }
        }
        .sheet(isPresented: $showingAllCommentsSheet) {
            DetailAllCommentsSheet(
                comments: comments,
                totalCount: commentsTotal,
                isLoadingMore: isLoadingMoreComments,
                hasMoreComments: hasMoreComments,
                onLoadMore: {
                    await loadMoreComments()
                },
                onClose: {
                    showingAllCommentsSheet = false
                }
            )
        }
        .confirmationDialog(
            "检测到本地播放记录",
            isPresented: $showingResumePrompt,
            titleVisibility: .visible
        ) {
            Button("续播") {
                guard let episode = pendingResumePromptEpisode else { return }
                let resumeSeconds = pendingResumePromptSeconds
                pendingResumePromptEpisode = nil
                pendingResumePromptSeconds = 0
                openEpisodePlayer(episodes, episode, displayName, resumeSeconds > 0 ? resumeSeconds : nil)
            }

            Button("从头开始") {
                guard let episode = pendingResumePromptEpisode else { return }
                pendingResumePromptEpisode = nil
                pendingResumePromptSeconds = 0
                openEpisodePlayer(episodes, episode, displayName, nil)
            }

            Button("取消", role: .cancel) {
                pendingResumePromptEpisode = nil
                pendingResumePromptSeconds = 0
            }
        } message: {
            if let episode = pendingResumePromptEpisode {
                Text("第 \(formattedEpisodeNumber(for: episode)) 集存在本地播放记录，是否继续播放？")
            }
        }
        .confirmationDialog(
            "是否标记为在看",
            isPresented: $showingMarkWatchingPrompt,
            titleVisibility: .visible
        ) {
            Button("标记为在看") {
                Task {
                    await markSubjectAsWatchingIfNeeded()
                }
            }

            Button("暂不", role: .cancel) {
                shouldPromptMarkWatchingAfterPlayerExit = false
            }
        } message: {
            Text("当前条目还没有收藏状态，是否将其标记为在看？")
        }
    }

    private var initialLoadingView: some View {
        ProgressView()
            .tint(.white)
            .focusable()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .accessibilityIdentifier("detail_loading_indicator")
    }

    private var detailContentView: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            // Layer 1: GPU 缓存双层背景，切换阶段仅做纯 GPU opacity 过渡（零逐帧模糊重算）
            GeometryReader { proxy in
                ZStack {
                    KFImage(backdropURL)
                        .setProcessor(isBackdropTMDB ? DefaultImageProcessor.default : BGMBackdropCropProcessor.default)
                        .resizable()
                        .placeholder {
                            Color.gray.opacity(0.25)
                        }
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay {
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    .black.opacity(0.84),
                                    .black.opacity(0.42),
                                    .clear
                                ]),
                                startPoint: .bottom,
                                endPoint: .top
                            )
                            .opacity(stage == .hero ? 1 : 0.35)
                            .animation(stageTransitionAnimation, value: stage)
                        }

                    KFImage(backdropURL)
                        .setProcessor(isBackdropTMDB ? DefaultImageProcessor.default : BGMBackdropCropProcessor.default)
                        .resizable()
                        .placeholder {
                            Color.gray.opacity(0.25)
                        }
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .scaleEffect(1.06)
                        .blur(radius: 44)
                        .clipped()
                        .overlay {
                            Color(white: 0.22)
                                .opacity(0.62)
                        }
                        .id(backdropURL)
                        .drawingGroup()
                        .opacity(stage == .detail ? 1 : 0)
                        .animation(stageTransitionAnimation, value: stage)
                }
            }
            .ignoresSafeArea()

            // Layer 2: 两段式独立舞台（常驻双舞台同步预览位置 + 非线性 spring 过渡 + UIKit ScrollView 焦点隔离）
            GeometryReader { screenProxy in
                let screenHeight = screenProxy.size.height
                let heroHeight = max(840, screenHeight - 150)
                let detailPeekOffsetY = max(0, screenHeight - 316)

                ZStack(alignment: .top) {
                    detailScrollView(screenWidth: screenProxy.size.width, screenHeight: screenHeight)
                        .offset(y: stage == .detail ? 0 : detailPeekOffsetY)
                        .animation(stageTransitionAnimation, value: stage)

                    heroSection(height: heroHeight)
                        .offset(y: stage == .hero ? 0 : -screenHeight)
                        .opacity(stage == .hero ? 1 : 0)
                        .animation(stageTransitionAnimation, value: stage)
                        .disabled(stage != .hero)
                        .allowsHitTesting(stage == .hero)
                }
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Hero Section

    private func heroSection(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let logoInfo = activeLogoInfo {
                let boxSize = AnimeDetailMetadataBuilder.logoBoxSize(for: logoInfo.aspectRatio)
                KFImage(logoInfo.url)
                    .resizable()
                    .placeholder {
                        Color.clear
                            .frame(width: boxSize.width, height: boxSize.height)
                    }
                    .aspectRatio(logoInfo.aspectRatio, contentMode: .fit)
                    .frame(width: boxSize.width, height: boxSize.height, alignment: .topLeading)
                    .shadow(color: .black.opacity(0.65), radius: 14, x: 0, y: 6)
                    .padding(.top, 60)
                    .padding(.leading, 80)
            }

            Spacer(minLength: 24)

            HStack(alignment: .bottom, spacing: 40) {
                VStack(alignment: .leading, spacing: 14) {
                    if cachedHasNewEpisodeBadge {
                        Text("新剧集")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .glassEffect(.regular, in: Capsule())
                    }

                    Text(displayName)
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 3)
                        .accessibilityIdentifier("detail_hero_title")

                    if !cachedHeroCategoryLine.isEmpty {
                        Text(cachedHeroCategoryLine)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                    }

                    Text(infoText)
                        .font(.system(size: 23))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(2...4)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 1180, alignment: .leading)

                    heroActionButtons
                        .padding(.top, 10)

                    if !episodes.isEmpty {
                        Color.clear
                            .frame(width: 1, height: 1)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("episodes_ready")
                            .accessibilityIdentifier("detail_episodes_ready")
                    }
                }

                Spacer(minLength: 20)

                if score > 0 || count > 0 {
                    DetailScoreBadgeView(
                        score: score,
                        count: count,
                        rank: rank
                    )
                }
            }
            .padding(.horizontal, 80)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .bottomLeading)
        .focusScope(heroFocusNamespace)
    }

    private func detailScrollView(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                scrolledCenteredHeaderView
                    .frame(maxWidth: .infinity)
                    .frame(height: 160, alignment: .center)
                    .opacity(stage == .detail ? 1 : 0)
                    .animation(stageTransitionAnimation, value: stage)
                    .accessibilityIdentifier("detail_scrolled_header")

                VStack(alignment: .leading, spacing: 44) {
                    // B. 剧集列表
                    if shouldShowEpisodesSection {
                        episodesSection
                    }

                    // C. 关联条目
                    if !relatedSubjects.isEmpty {
                        relatedSubjectsSection
                    }

                    // D. 角色与声优
                    if !characters.isEmpty {
                        charactersSection
                    }

                    // E. 制作人员
                    if !persons.isEmpty {
                        staffSection
                    }

                    // F. 番剧吐槽
                    if !comments.isEmpty {
                        commentsSection(screenWidth: screenWidth)
                    }

                    // G. 底部深色信息与标签区
                    if !cachedInfoItems.isEmpty || !cachedTagGroups.isEmpty {
                        DetailFooterInfoTagsView(
                            infoItems: cachedInfoItems,
                            tagGroups: cachedTagGroups,
                            availableWidth: max(960, screenWidth - 120)
                        )
                        .focused($isFooterFocused)
                        .padding(.top, 12)
                    }
                }
                .frame(minHeight: max(600, screenHeight - 160), alignment: .top)
            }
            .background(VerticalScrollViewInteractionBridge(isEnabled: stage == .detail))
        }
        .scrollPosition($verticalScrollPosition)
        .focusScope(detailFocusNamespace)
    }

    private var heroActionButtons: some View {
        HStack(spacing: 24) {
            Button(action: handlePlayButtonTap) {
                Label(playButtonTitle, systemImage: "play.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("detail_hero_play_button")
            .prefersDefaultFocus(lastHeroFocusField == .playButton, in: heroFocusNamespace)
            .focused($focusedField, equals: .playButton)
            .onMoveCommand { direction in
                if direction == .down {
                    enterDetailStage()
                }
            }

            Menu {
                ForEach(subjectCollectionMenuOptions, id: \.rawValue) { option in
                    Button {
                        handleSubjectCollectionMenuSelection(option)
                    } label: {
                        Label(option.title, systemImage: option.systemImage)
                    }
                }
            } label: {
                Label(subjectCollectionButtonTitle, systemImage: subjectCollectionButtonSystemImage)
                    .font(.system(size: 21, weight: .semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("detail_hero_collection_button")
            .prefersDefaultFocus(lastHeroFocusField == .collectionButton, in: heroFocusNamespace)
            .focused($focusedField, equals: .collectionButton)
            .onMoveCommand { direction in
                if direction == .down {
                    enterDetailStage()
                }
            }

            Button(action: { showingFullInfo = true }) {
                Image(systemName: "info")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .padding(10)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityIdentifier("detail_hero_info_button")
            .prefersDefaultFocus(lastHeroFocusField == .infoButton, in: heroFocusNamespace)
            .focused($focusedField, equals: .infoButton)
            .onMoveCommand { direction in
                if direction == .down {
                    enterDetailStage()
                }
            }
        }
        .onMoveCommand { direction in
            if direction == .down {
                enterDetailStage()
            }
        }
    }

    @ViewBuilder
    private var scrolledCenteredHeaderView: some View {
        if let logoInfo = activeLogoInfo {
            KFImage(logoInfo.url)
                .resizable()
                .aspectRatio(logoInfo.aspectRatio, contentMode: .fit)
                .frame(maxWidth: 560, maxHeight: 110, alignment: .center)
                .shadow(color: .black.opacity(0.6), radius: 10, x: 0, y: 4)
        } else {
            Text(displayName)
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 120)
                .shadow(color: .black.opacity(0.6), radius: 8, x: 0, y: 3)
        }
    }

    // MARK: - Content Sections

    private var shouldShowEpisodesSection: Bool {
        AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(
            subject: subject,
            episodes: episodes,
            isEpisodesLoading: isEpisodesLoading
        )
    }

    private var topmostShelfKind: DetailShelfKind? {
        if shouldShowEpisodesSection {
            return .episodes
        }
        if !relatedSubjects.isEmpty {
            return .related
        }
        if !characters.isEmpty {
            return .characters
        }
        if !persons.isEmpty {
            return .staff
        }
        if !comments.isEmpty {
            return .comments
        }
        return nil
    }

    private func shelfTitleOpacity(for kind: DetailShelfKind) -> Double {
        (topmostShelfKind == kind && stage != .detail) ? 0 : 1
    }

    private var preferredEpisodeIDForDetailEntry: Int? {
        if let lastFocusedEpisodeID, episodes.contains(where: { $0.id == lastFocusedEpisodeID }) {
            return lastFocusedEpisodeID
        }
        return firstUnwatchedEpisode?.id ?? episodes.first?.id
    }

    private var episodesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("剧集列表")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .opacity(stage == .detail ? 1 : 0)
                .offset(y: isShelfTitleLifted ? -16 : 0)
                .animation(stageTransitionAnimation, value: stage)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isShelfTitleLifted)

            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 40) {
                        if isEpisodesLoading && episodes.isEmpty {
                            ForEach(0..<6, id: \.self) { _ in
                                EpisodeSkeletonCardView()
                            }
                        } else {
                            ForEach(Array(episodes.enumerated()), id: \.element.id) { index, episode in
                                let text = cachedEpisodeTexts[episode.id]
                                EpisodeCardView(
                                    episodeInfo: episode,
                                    sessionTitle: displayName,
                                    stillURL: episodeStills[episode.id],
                                    isWatched: effectiveIsWatched(for: episode),
                                    isFocused: focusedEpisodeID == episode.id,
                                    precomputedTitleLine: text?.titleLine,
                                    precomputedSynopsis: text?.synopsis,
                                    precomputedAirdate: text?.airdate,
                                    accessibilityID: "detail_episode_card_\(index)",
                                    onMoveUp: returnToHeroStage,
                                    onOpenDetail: {
                                        handleEpisodeDetailOpen(episode)
                                    },
                                    onOpenPlayer: {
                                        handleEpisodeCardTap(episode)
                                    },
                                    onToggleWatched: {
                                        handleEpisodeWatchToggle(episode)
                                    }
                                )
                                .id(episode.id)
                                .prefersDefaultFocus(episode.id == preferredEpisodeIDForDetailEntry, in: detailFocusNamespace)
                                .focused($focusedEpisodeID, equals: episode.id)
                            }
                        }
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 36)
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 80, for: .scrollContent)
                .scrollPosition(id: $scrolledEpisodeID)
                .onChange(of: scrolledEpisodeID) { _, newScrolledID in
                    guard let newScrolledID else { return }
                    manualLeadingEpisodeID = newScrolledID
                    updateTitleLiftState(for: focusedEpisodeID)
                }
                .onChange(of: focusedEpisodeID) { oldID, newID in
                    if let newID {
                        lastFocusedEpisodeID = newID
                        lastDetailFocusTarget = .episode(newID)
                        dropShelfTitles(except: .episodes)
                        if oldID == nil && stage == .detail && hasScrolledBelowEpisodes {
                            hasScrolledBelowEpisodes = false
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.90)) {
                                verticalScrollPosition.scrollTo(y: 0)
                            }
                        }
                    }
                    updateTitleLiftState(for: newID)
                }
                .onChange(of: firstUnwatchedEpisode?.id) { _, episodeID in
                    guard let episodeID, lastFocusedEpisodeID == nil else { return }
                    didPerformInitialEpisodeScroll = true
                    if stage == .hero {
                        scrollProxy.scrollTo(episodeID, anchor: .leading)
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            scrollProxy.scrollTo(episodeID, anchor: .leading)
                        }
                    }
                }
                .onAppear {
                    guard !didPerformInitialEpisodeScroll,
                          let targetID = preferredEpisodeIDForDetailEntry,
                          targetID != episodes.first?.id else {
                        return
                    }
                    didPerformInitialEpisodeScroll = true
                    DispatchQueue.main.async {
                        scrollProxy.scrollTo(targetID, anchor: .leading)
                    }
                }
            }
        }
        .onMoveCommand { direction in
            if direction == .up {
                returnToHeroStage()
            }
        }
        .focusSection()
    }

    private var relatedSubjectsSection: some View {
        let relatedMoveUpHandler: (() -> Void)? = (topmostShelfKind == .related)
            ? { returnToHeroStage() }
            : nil

        return VStack(alignment: .leading, spacing: 6) {
            Text("关联条目")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .opacity(shelfTitleOpacity(for: .related))
                .offset(y: isRelatedTitleLifted ? -16 : 0)
                .animation(stageTransitionAnimation, value: stage)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isRelatedTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 40) {
                    ForEach(Array(relatedSubjects.enumerated()), id: \.element.id) { index, item in
                        DetailRelatedSubjectCardView(
                            item: item,
                            isFocused: focusedRelatedSubjectID == item.id,
                            accessibilityID: "detail_related_card_\(index)",
                            onMoveUp: relatedMoveUpHandler
                        ) {
                            guard item.type == 2 else { return }
                            openAnimeDetail(item.id)
                        }
                        .id(item.id)
                        .focused($focusedRelatedSubjectID, equals: item.id)
                        .onAppear {
                            triggerLoadMoreRelatedSubjectsIfNeeded(index: index)
                        }
                    }

                    if isLoadingMoreRelatedSubjects {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 90, height: 366)
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledRelatedSubjectID)
            .onChange(of: scrolledRelatedSubjectID) { _, newScrolledID in
                guard let newScrolledID else { return }
                manualLeadingRelatedSubjectID = newScrolledID
                updateRelatedTitleLiftState(for: focusedRelatedSubjectID)
            }
            .onChange(of: focusedRelatedSubjectID) { _, newID in
                if let newID {
                    hasScrolledBelowEpisodes = (topmostShelfKind != .related)
                    lastDetailFocusTarget = .relatedSubject(newID)
                    dropShelfTitles(except: .related)
                    if let index = cachedRelatedSubjectIDs.firstIndex(of: newID) {
                        triggerLoadMoreRelatedSubjectsIfNeeded(index: index)
                    }
                }
                updateRelatedTitleLiftState(for: newID)
            }
        }
        .onMoveCommand { direction in
            if direction == .up, topmostShelfKind == .related {
                returnToHeroStage()
            }
        }
        .focusSection()
    }

    private var charactersSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("角色与声优")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .opacity(shelfTitleOpacity(for: .characters))
                .offset(y: isCharactersTitleLifted ? -16 : 0)
                .animation(stageTransitionAnimation, value: stage)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isCharactersTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 50) {
                    ForEach(Array(cachedDisplayedCharacters.enumerated()), id: \.element.id) { index, character in
                        DetailCircularPersonCardView(
                            imageURL: character.images?.preferredURL,
                            primaryText: character.name,
                            secondaryText: character.primaryActorName ?? (character.relation.isEmpty ? nil : character.relation),
                            isFocused: focusedCharacterID == character.id,
                            action: {
                                openCharacterDetail(character.id)
                            }
                        )
                        .id(character.id)
                        .focused($focusedCharacterID, equals: character.id)
                        .onAppear {
                            triggerLoadMoreCharactersIfNeeded(index: index)
                        }
                    }

                    if isLoadingMoreCharacters {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 90, height: 224)
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledCharacterID)
            .onChange(of: scrolledCharacterID) { _, newScrolledID in
                guard let newScrolledID else { return }
                manualLeadingCharacterID = newScrolledID
                updateCharactersTitleLiftState(for: focusedCharacterID)
            }
            .onChange(of: focusedCharacterID) { _, newID in
                if let newID {
                    hasScrolledBelowEpisodes = (topmostShelfKind != .characters)
                    lastDetailFocusTarget = .character(newID)
                    dropShelfTitles(except: .characters)
                    if let index = cachedDisplayedCharacterIDs.firstIndex(of: newID) {
                        triggerLoadMoreCharactersIfNeeded(index: index)
                    }
                }
                updateCharactersTitleLiftState(for: newID)
            }
        }
        .onMoveCommand { direction in
            if direction == .up, topmostShelfKind == .characters {
                returnToHeroStage()
            }
        }
        .focusSection()
    }

    private var staffSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("制作人员")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .opacity(shelfTitleOpacity(for: .staff))
                .offset(y: isStaffTitleLifted ? -16 : 0)
                .animation(stageTransitionAnimation, value: stage)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isStaffTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 50) {
                    ForEach(Array(cachedDisplayedPersons.enumerated()), id: \.element.uniqueKey) { index, person in
                        DetailCircularPersonCardView(
                            imageURL: person.images?.preferredURL,
                            primaryText: person.name,
                            secondaryText: person.relation.isEmpty ? nil : person.relation,
                            isFocused: focusedStaffKey == person.uniqueKey
                        )
                        .id(person.uniqueKey)
                        .focused($focusedStaffKey, equals: person.uniqueKey)
                        .onAppear {
                            triggerLoadMoreStaffIfNeeded(index: index)
                        }
                    }

                    if isLoadingMoreStaff {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 90, height: 224)
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledStaffKey)
            .onChange(of: scrolledStaffKey) { _, newScrolledKey in
                guard let newScrolledKey else { return }
                manualLeadingStaffKey = newScrolledKey
                updateStaffTitleLiftState(for: focusedStaffKey)
            }
            .onChange(of: focusedStaffKey) { _, newKey in
                if let newKey {
                    hasScrolledBelowEpisodes = (topmostShelfKind != .staff)
                    lastDetailFocusTarget = .staff(newKey)
                    dropShelfTitles(except: .staff)
                    if let index = cachedDisplayedPersonKeys.firstIndex(of: newKey) {
                        triggerLoadMoreStaffIfNeeded(index: index)
                    }
                }
                updateStaffTitleLiftState(for: newKey)
            }
        }
        .onMoveCommand { direction in
            if direction == .up, topmostShelfKind == .staff {
                returnToHeroStage()
            }
        }
        .focusSection()
    }

    private func commentsSection(screenWidth: CGFloat) -> some View {
        let layout = AnimeDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: comments,
            totalCount: commentsTotal,
            availableWidth: max(960, screenWidth - 160),
            cardHeight: 230,
            spacing: 44
        )
        let firstCommentFocusID = layout.displayedComments.first.map { CommentShelfItemID.comment($0.id) }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("吐槽箱")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)

                if commentsTotal > 0 {
                    Text("\(commentsTotal)条评价")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 80)
            .opacity(shelfTitleOpacity(for: .comments))
            .offset(y: isCommentsTitleLifted ? -16 : 0)
            .animation(stageTransitionAnimation, value: stage)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isCommentsTitleLifted)

            HStack(alignment: .top, spacing: 44) {
                ForEach(Array(layout.displayedComments.enumerated()), id: \.element.id) { index, item in
                    DetailCommentCardView(
                        comment: item,
                        cardWidth: layout.commentCardWidth,
                        cardHeight: 230,
                        accessibilityID: "detail_comment_card_\(index)"
                    ) {
                        selectedCommentForSheet = item
                    }
                    .focused($focusedCommentID, equals: .comment(item.id))
                }

                if layout.showsAllCommentsCard {
                    DetailAllCommentsCardView(
                        size: layout.allCommentsCardWidth,
                        accessibilityID: "detail_comments_all_button"
                    ) {
                        showingAllCommentsSheet = true
                    }
                    .focused($focusedCommentID, equals: .allComments)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 80)
            .padding(.top, 22)
            .padding(.bottom, 26)
            .onChange(of: focusedCommentID) { _, newID in
                if let newID {
                    hasScrolledBelowEpisodes = (topmostShelfKind != .comments)
                    lastDetailFocusTarget = .comment(newID)
                    dropShelfTitles(except: .comments)
                }
                let shouldLift = (newID != nil && newID == firstCommentFocusID)
                if isCommentsTitleLifted != shouldLift {
                    isCommentsTitleLifted = shouldLift
                }
            }
        }
        .onMoveCommand { direction in
            if direction == .up, topmostShelfKind == .comments {
                returnToHeroStage()
            }
        }
        .focusSection()
    }

    // MARK: - Vertical Stage Transition Logic

    private var hasLowerDetailContent: Bool {
        if shouldShowEpisodesSection || !relatedSubjects.isEmpty || !characters.isEmpty || !persons.isEmpty || !comments.isEmpty {
            return true
        }
        return !cachedInfoItems.isEmpty || !cachedTagGroups.isEmpty
    }

    private var isAnyDetailItemFocused: Bool {
        focusedEpisodeID != nil
            || focusedRelatedSubjectID != nil
            || focusedCharacterID != nil
            || focusedStaffKey != nil
            || focusedCommentID != nil
            || isFooterFocused
    }

    private func enterDetailStage() {
        guard stage == .hero, hasLowerDetailContent else { return }
        stageFocusTask?.cancel()
        hasScrolledBelowEpisodes = false
        if let currentField = focusedField {
            lastHeroFocusField = currentField
        }
        verticalScrollPosition.scrollTo(y: 0)
        withAnimation(stageTransitionAnimation) {
            stage = .detail
        }
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .detail else { return }
            focusTopmostDetailItem()
            verticalScrollPosition.scrollTo(y: 0)
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, stage == .detail else { return }
            if !isAnyDetailItemFocused {
                focusTopmostDetailItem()
            }
            if !hasScrolledBelowEpisodes {
                verticalScrollPosition.scrollTo(y: 0)
            }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, stage == .detail else { return }
            if !isAnyDetailItemFocused {
                focusTopmostDetailItem()
            }
            if !hasScrolledBelowEpisodes {
                verticalScrollPosition.scrollTo(y: 0)
            }
            try? await Task.sleep(for: .milliseconds(130))
            guard !Task.isCancelled, stage == .detail else { return }
            if !isAnyDetailItemFocused {
                focusTopmostDetailItem()
            }
            if !hasScrolledBelowEpisodes {
                verticalScrollPosition.scrollTo(y: 0)
            }
        }
    }

    private func returnToHeroStage() {
        guard stage == .detail else { return }
        stageFocusTask?.cancel()
        if let currentEpisode = focusedEpisodeID {
            lastFocusedEpisodeID = currentEpisode
        }
        hasScrolledBelowEpisodes = false
        dropShelfTitles()
        verticalScrollPosition.scrollTo(y: 0)
        focusedEpisodeID = nil
        focusedRelatedSubjectID = nil
        focusedCharacterID = nil
        focusedStaffKey = nil
        focusedCommentID = nil
        withAnimation(stageTransitionAnimation) {
            stage = .hero
        }
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .hero else { return }
            focusedField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
            focusedField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
            focusedField = lastHeroFocusField
        }
    }

    private func scheduleInitialHeroFocusAfterReveal() {
        stageFocusTask?.cancel()
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .hero else { return }
            focusedField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
            focusedField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
            focusedField = lastHeroFocusField
        }
    }

    private func restoreFocusAfterReturn() {
        stageFocusTask?.cancel()
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            switch stage {
            case .hero:
                focusedField = lastHeroFocusField
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
                focusedField = lastHeroFocusField
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, stage == .hero, focusedField == nil else { return }
                focusedField = lastHeroFocusField
            case .detail:
                focusSavedDetailTarget()
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled, stage == .detail, !isAnyDetailItemFocused else { return }
                focusSavedDetailTarget()
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, stage == .detail, !isAnyDetailItemFocused else { return }
                focusSavedDetailTarget()
            }
        }
    }

    private func focusSavedDetailTarget() {
        switch lastDetailFocusTarget {
        case .episode(let id) where shouldShowEpisodesSection && episodes.contains(where: { $0.id == id }):
            focusedEpisodeID = id
        case .relatedSubject(let id) where relatedSubjects.contains(where: { $0.id == id }):
            focusedRelatedSubjectID = id
        case .character(let id) where characters.contains(where: { $0.id == id }):
            focusedCharacterID = id
        case .staff(let key) where persons.contains(where: { $0.uniqueKey == key }):
            focusedStaffKey = key
        case .comment(let id):
            focusedCommentID = id
        case .footer:
            isFooterFocused = true
        default:
            focusTopmostDetailItem()
        }
    }

    private func focusTopmostDetailItem() {
        if shouldShowEpisodesSection && !episodes.isEmpty {
            focusedEpisodeID = preferredEpisodeIDForDetailEntry
        } else if let firstRelated = relatedSubjects.first {
            focusedRelatedSubjectID = firstRelated.id
        } else if let firstCharacter = cachedDisplayedCharacters.first {
            focusedCharacterID = firstCharacter.id
        } else if let firstPerson = cachedDisplayedPersons.first {
            focusedStaffKey = firstPerson.uniqueKey
        } else if let firstComment = comments.first {
            focusedCommentID = .comment(firstComment.id)
        } else {
            isFooterFocused = true
        }
    }

    // MARK: - Shelf Title Lift Logic

    private func dropShelfTitles(except activeShelf: DetailShelfKind? = nil) {
        if activeShelf != .episodes, isShelfTitleLifted {
            isShelfTitleLifted = false
        }
        if activeShelf != .related, isRelatedTitleLifted {
            isRelatedTitleLifted = false
        }
        if activeShelf != .characters, isCharactersTitleLifted {
            isCharactersTitleLifted = false
        }
        if activeShelf != .staff, isStaffTitleLifted {
            isStaffTitleLifted = false
        }
        if activeShelf != .comments, isCommentsTitleLifted {
            isCommentsTitleLifted = false
        }
    }

    /// 同步更新各横滑列表标题的抬高状态，杜绝异步滚动动画导致的脱节或延迟弹跳
    private func updateShelfTitleLift<ID: Equatable>(
        for focusedID: ID?,
        orderedIDs: [ID],
        scrolledID: ID?,
        fallbackLeadingID: ID?,
        manualLeadingID: inout ID?,
        isLifted: inout Bool
    ) {
        guard let focusedID,
              let newIndex = orderedIDs.firstIndex(of: focusedID) else {
            return
        }

        let effectiveLeadingID = manualLeadingID ?? scrolledID ?? fallbackLeadingID ?? orderedIDs.first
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

    private func updateTitleLiftState(for episodeID: Int?) {
        updateShelfTitleLift(
            for: episodeID,
            orderedIDs: cachedEpisodeIDs,
            scrolledID: scrolledEpisodeID,
            fallbackLeadingID: firstUnwatchedEpisode?.id,
            manualLeadingID: &manualLeadingEpisodeID,
            isLifted: &isShelfTitleLifted
        )
    }

    private func updateRelatedTitleLiftState(for subjectID: Int?) {
        updateShelfTitleLift(
            for: subjectID,
            orderedIDs: cachedRelatedSubjectIDs,
            scrolledID: scrolledRelatedSubjectID,
            fallbackLeadingID: relatedSubjects.first?.id,
            manualLeadingID: &manualLeadingRelatedSubjectID,
            isLifted: &isRelatedTitleLifted
        )
    }

    private func updateCharactersTitleLiftState(for characterID: Int?) {
        updateShelfTitleLift(
            for: characterID,
            orderedIDs: cachedDisplayedCharacterIDs,
            scrolledID: scrolledCharacterID,
            fallbackLeadingID: cachedDisplayedCharacters.first?.id,
            manualLeadingID: &manualLeadingCharacterID,
            isLifted: &isCharactersTitleLifted
        )
    }

    private func updateStaffTitleLiftState(for personKey: String?) {
        updateShelfTitleLift(
            for: personKey,
            orderedIDs: cachedDisplayedPersonKeys,
            scrolledID: scrolledStaffKey,
            fallbackLeadingID: cachedDisplayedPersons.first?.uniqueKey,
            manualLeadingID: &manualLeadingStaffKey,
            isLifted: &isStaffTitleLifted
        )
    }

    // MARK: - Computed Display Metadata

    private enum TitleDisplayMode: Equatable {
        case chineseLogo(url: URL, aspectRatio: Double)
        case originalLogo(url: URL, aspectRatio: Double)
        case text(String)
    }

    private var titleDisplayMode: TitleDisplayMode {
        if let logos = mapEntry?.logos {
            if let zh = logos.logos["zh"],
               let url = URL(string: "https://image.tmdb.org/t/p/w500" + zh.filePath) {
                return .chineseLogo(url: url, aspectRatio: zh.aspectRatio)
            }
            let origLang = logos.originalLanguage ?? "ja"
            if let orig = logos.logos[origLang],
               let url = URL(string: "https://image.tmdb.org/t/p/w500" + orig.filePath) {
                return .originalLogo(url: url, aspectRatio: orig.aspectRatio)
            }
        }
        return .text(displayName)
    }

    private var activeLogoInfo: (url: URL, aspectRatio: Double)? {
        switch titleDisplayMode {
        case .chineseLogo(let url, let aspect), .originalLogo(let url, let aspect):
            return (url, aspect)
        case .text:
            return nil
        }
    }

    private var displayName: String {
        if let nameCN = subject?.nameCN, !nameCN.isEmpty { return nameCN }
        return subject?.name ?? "加载中..."
    }

    private var originalTitle: String {
        subject?.name ?? ""
    }

    private var infoText: String {
        if let summary = subject?.summary, !summary.isEmpty { return summary }
        if let info = subject?.info, !info.isEmpty { return info }
        return "暂无简介"
    }

    private var score: Double {
        subject?.rating.score ?? 0
    }

    private var count: Int {
        subject?.rating.total ?? 0
    }

    private var rank: Int {
        subject?.rating.rank ?? 0
    }

    private var watchedEpisodeIDs: Set<Int> {
        cachedWatchedEpisodeIDs
    }

    private var hasWatchedRecord: Bool {
        cachedHasWatchedRecord
    }

    private var allEpisodesWatched: Bool {
        cachedAllEpisodesWatched
    }

    private var firstUnwatchedEpisode: BgmEpisodeInfo? {
        cachedFirstUnwatchedEpisode
    }

    private var playButtonTitle: String {
        guard hasWatchedRecord, !allEpisodesWatched, let episode = firstUnwatchedEpisode else {
            return "立刻播放"
        }
        return "继续播放第\(formattedEpisodeNumber(for: episode))集"
    }

    private var subjectCollectionButtonTitle: String {
        guard let collectionType = subjectCollectionType,
              let subjectCollectionType = SubjectCollectionType(rawValue: collectionType) else {
            return "追番"
        }

        switch subjectCollectionType {
        case .wish:
            return "想看"
        case .collected:
            return "看过"
        case .watching:
            return "在看"
        case .onHold:
            return "搁置"
        case .dropped:
            return "抛弃"
        }
    }

    private var subjectCollectionButtonSystemImage: String {
        guard let collectionType = subjectCollectionType,
              let subjectCollectionType = SubjectCollectionType(rawValue: collectionType) else {
            return "star.fill"
        }

        switch subjectCollectionType {
        case .wish:
            return "calendar.badge.plus"
        case .collected:
            return "checkmark.circle"
        case .watching:
            return "livephoto.play"
        case .onHold:
            return "clock.badge.questionmark"
        case .dropped:
            return "slash.circle"
        }
    }

    private var subjectCollectionMenuOptions: [SubjectCollectionType] {
        [.wish, .watching, .collected, .onHold, .dropped]
    }

    // MARK: - Data Loading & Actions

    private func loadData() async {
        let bgmRepo = BangumiRepository()
        var authenticatedProfile: UserProfile?
        let generation = await MainActor.run { () -> Int in
            didLoadSubjectCollectionState = false
            shelfLoadGeneration += 1
            return shelfLoadGeneration
        }
        do {
            let profile = try await AniTVDatabase.currentUserProfile(in: database)
            authenticatedProfile = profile
            await MainActor.run {
                currentProfile = profile
            }
        } catch {
            print("Failed to load current profile: \(error)")
        }

        let bgmUserID = (authenticatedProfile?.isAuthenticated == true)
            ? authenticatedProfile?.effectiveBgmUserID
            : nil

        await MainActor.run {
            if episodes.isEmpty {
                isEpisodesLoading = true
            }
        }

        // 非阻塞背景图与标题 Logo 并发预取（优先命中本地缓存，不阻塞首屏门控）
        Task {
            let tmdbRepo = TMDBRepository()
            async let backdropTask = tmdbRepo.getBackdrop(subjectId: bgmId)
            async let entryTask = TmdbSubjectMapManager.shared.lookup(subjectId: bgmId)
            let (backdrop, entry) = await (backdropTask, entryTask)
            await MainActor.run {
                self.mapEntry = entry
                if !backdrop.isEmpty {
                    self.backdropURL = URL(string: backdrop)
                }
            }
        }

        if bgmUserID == nil {
            await MainActor.run {
                subjectCollectionType = nil
                didLoadSubjectCollectionState = false
                userEpisodeCollectionTypesByEpisodeID = [:]
                localResumeSecondsByEpisodeID = [:]
            }
        }

        // 1. 核心数据：条目详情（p1 登录态下直接内嵌用户收藏状态 interest）
        let subjectTask = Task {
            do {
                let result = try await bgmRepo.getSubjectWithUserInterest(subjectID: bgmId)
                await MainActor.run {
                    subject = result.subject
                    if backdropURL == nil, let large = result.subject.images?.large {
                        backdropURL = URL(string: large)
                    }
                    if bgmUserID != nil {
                        subjectCollectionType = result.interest?.type
                        didLoadSubjectCollectionState = true
                    }
                    rebuildSubjectCaches()
                }
            } catch {
                if bgmUserID != nil {
                    await MainActor.run {
                        subjectCollectionType = nil
                        didLoadSubjectCollectionState = true
                    }
                }
                print("Failed to load subject detail: \(error)")
            }
        }

        // 2. 核心数据：剧集列表（p1 登录态下直接内嵌每集观看状态 collection.status）
        let episodesTask = Task {
            do {
                let result = try await bgmRepo.getEpisodesWithUserCollections(id: bgmId)
                await MainActor.run {
                    episodes = result.episodes
                    if bgmUserID != nil {
                        userEpisodeCollectionTypesByEpisodeID = Dictionary(
                            uniqueKeysWithValues: result.userEpisodeCollections.map { ($0.episode.id, $0.type) }
                        )
                    }
                    isEpisodesLoading = false
                    rebuildEpisodeCaches()
                }
                Task {
                    let stills = await TMDBEpisodeStillRepository.shared.getEpisodeStills(
                        subjectId: bgmId,
                        episodes: result.episodes,
                        database: database
                    )
                    await MainActor.run {
                        self.episodeStills = stills
                    }
                }
                if let bgmUserID {
                    do {
                        let localStates = try await AniTVDatabase.localEpisodeWatchStates(
                            bgmUserID: bgmUserID,
                            episodeIDs: result.episodes.map(\.id),
                            in: database
                        )
                        await MainActor.run {
                            localResumeSecondsByEpisodeID = Dictionary(
                                uniqueKeysWithValues: localStates.map { ($0.episodeID, $0.playheadSeconds) }
                            )
                        }
                    } catch {
                        print("Failed to load local episode watch states: \(error)")
                    }
                }
            } catch {
                await MainActor.run {
                    isEpisodesLoading = false
                }
                print("Failed to load episodes: \(error)")
            }
        }

        // 四个次级栏目各自独立并发加载，不阻塞首屏门控
        Task {
            guard let batch = try? await bgmRepo.getRelatedSubjectsBatch(
                subjectID: bgmId,
                cursor: BgmRelatedSubjectsCursor(),
                pageSize: shelfPageSize
            ) else { return }
            await MainActor.run {
                guard generation == shelfLoadGeneration else { return }
                self.relatedSubjects = batch.items
                self.relatedSubjectsCursor = batch.nextCursor
                self.hasMoreRelatedSubjects = batch.nextCursor.hasMore
                self.isLoadingMoreRelatedSubjects = false
                self.rebuildRelatedCaches()
            }
        }

        Task {
            guard let page = try? await bgmRepo.getSubjectCharacters(
                subjectID: bgmId,
                limit: shelfPageSize,
                offset: 0
            ) else { return }
            await MainActor.run {
                guard generation == shelfLoadGeneration else { return }
                self.characters = page.data
                self.charactersTotal = page.total
                self.charactersNextOffset = page.data.count
                self.hasMoreCharacters = !page.data.isEmpty && page.data.count < page.total
                self.isLoadingMoreCharacters = false
                self.rebuildCharacterCaches()
            }
        }

        Task {
            guard let page = try? await bgmRepo.getSubjectPersons(
                subjectID: bgmId,
                limit: shelfPageSize,
                offset: 0
            ) else { return }
            await MainActor.run {
                guard generation == shelfLoadGeneration else { return }
                self.persons = page.persons
                self.staffTotal = page.total
                self.staffNextOffset = page.rawCount
                self.hasMoreStaff = page.rawCount > 0 && page.rawCount < page.total
                self.isLoadingMoreStaff = false
                self.rebuildStaffCaches()
            }
        }

        Task {
            guard let fetchedComments = try? await bgmRepo.getSubjectComments(subjectID: bgmId, limit: 20, offset: 0) else { return }
            let nonEmpty = fetchedComments.data
                .filter { !$0.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .sorted { $0.updatedAt > $1.updatedAt }
            await MainActor.run {
                self.comments = nonEmpty
                self.commentsTotal = fetchedComments.total
                self.commentsNextOffset = fetchedComments.data.count
                self.hasMoreComments = !fetchedComments.data.isEmpty && fetchedComments.data.count < fetchedComments.total
            }
        }

        await subjectTask.value
        await episodesTask.value

        await MainActor.run {
            rebuildWatchCaches()
            rebuildSubjectCaches()
            if !isInitialContentReady {
                withAnimation(.easeInOut(duration: 0.38)) {
                    isInitialContentReady = true
                }
                scheduleInitialHeroFocusAfterReveal()
            }
            if shouldPromptMarkWatchingAfterPlayerExit,
               currentProfile?.isAuthenticated == true,
               didLoadSubjectCollectionState,
               subjectCollectionType == nil {
                showingMarkWatchingPrompt = true
            } else {
                shouldPromptMarkWatchingAfterPlayerExit = false
                showingMarkWatchingPrompt = false
            }
        }
    }

    private func formattedEpisodeNumber(for episode: BgmEpisodeInfo) -> String {
        let value = episode.ep > 0 ? episode.ep : episode.sort
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }

    private func handlePlayButtonTap() {
        guard let episode = firstUnwatchedEpisode else { return }

        Task {
            await openEpisodeFromPrimaryAction(episode)
        }
    }

    private func handleEpisodeCardTap(_ episode: BgmEpisodeInfo) {
        Task {
            await openEpisodeFromEpisodeCard(episode)
        }
    }

    private func handleEpisodeDetailOpen(_ episode: BgmEpisodeInfo) {
        let route = EpisodeDetailRoute(
            episodes: episodes,
            episodeID: episode.id,
            sessionTitle: displayName,
            heroCategoryLine: cachedHeroCategoryLine,
            stillURL: episodeStills[episode.id],
            subjectBackdropURL: isBackdropTMDB ? backdropURL : nil,
            bgmPosterURL: subject?.images.flatMap { URL(string: $0.large) },
            inheritedInfoItems: EpisodeDetailMetadataBuilder.inheritedSubjectInfoItems(from: cachedInfoItems),
            isInitiallyWatched: cachedWatchedEpisodeIDs.contains(episode.id),
            initialLocalResumeSeconds: localResumeSecondsByEpisodeID[episode.id] ?? 0,
            subjectCollectionType: subjectCollectionType
        )
        openEpisodeDetail(route)
    }

    private func handleEpisodeWatchToggle(_ episode: BgmEpisodeInfo) {
        Task {
            await toggleEpisodeWatchStatus(episode)
        }
    }

    private func handleSubjectCollectionMenuSelection(_ collectionType: SubjectCollectionType) {
        Task {
            await updateSubjectCollection(collectionType)
        }
    }

    private func openEpisodeFromPrimaryAction(_ episode: BgmEpisodeInfo) async {
        let resumeSeconds = await loadLocalResumeSeconds(for: episode)
        await MainActor.run {
            guard let resumeSeconds, resumeSeconds > 0 else {
                openEpisodePlayer(episodes, episode, displayName, nil)
                return
            }
            pendingResumePromptEpisode = episode
            pendingResumePromptSeconds = resumeSeconds
            showingResumePrompt = true
        }
    }

    private func openEpisodeFromEpisodeCard(_ episode: BgmEpisodeInfo) async {
        if effectiveIsWatched(for: episode) {
            await MainActor.run {
                openEpisodePlayer(episodes, episode, displayName, nil)
            }
            return
        }

        let resumeSeconds = await loadLocalResumeSeconds(for: episode)
        await MainActor.run {
            guard let resumeSeconds, resumeSeconds > 0 else {
                openEpisodePlayer(episodes, episode, displayName, nil)
                return
            }
            pendingResumePromptEpisode = episode
            pendingResumePromptSeconds = resumeSeconds
            showingResumePrompt = true
        }
    }

    private func toggleEpisodeWatchStatus(_ episode: BgmEpisodeInfo) async {
        guard currentProfile?.isAuthenticated == true else { return }
        let bgmUserID = currentProfile?.effectiveBgmUserID

        let shouldMarkWatched = !effectiveIsWatched(for: episode)
        let repository = BangumiRepository()

        do {
            try await repository.setEpisodeCollectionType(
                episodeID: episode.id,
                type: shouldMarkWatched ? 2 : 0
            )

            if shouldMarkWatched, let bgmUserID {
                try await AniTVDatabase.upsertLocalEpisodeWatchState(
                    bgmUserID: bgmUserID,
                    episodeID: episode.id,
                    type: LocalEpisodeWatchState.watchingType,
                    updatedAt: 0,
                    playheadSeconds: 0,
                    in: database
                )
            }

            if shouldMarkWatched {
                let didFinishAllEpisodes = episodes.allSatisfy { candidate in
                    if candidate.id == episode.id {
                        return true
                    }
                    return effectiveIsWatched(for: candidate)
                }
                let targetSubjectCollectionType =
                    didFinishAllEpisodes
                    ? SubjectCollectionType.collected.rawValue
                    : SubjectCollectionType.watching.rawValue

                if subjectCollectionType != targetSubjectCollectionType {
                    try await repository.setSubjectCollectionType(
                        subjectID: bgmId,
                        type: targetSubjectCollectionType
                    )
                }
            } else if subjectCollectionType == SubjectCollectionType.collected.rawValue {
                try await repository.setSubjectCollectionType(
                    subjectID: bgmId,
                    type: SubjectCollectionType.watching.rawValue
                )
            }

            await MainActor.run {
                localResumeSecondsByEpisodeID[episode.id] = 0
                rebuildWatchCaches()
                detailRefreshToken += 1
            }
        } catch {
            print("Failed to update episode watch status: \(error)")
        }
    }

    private func markSubjectAsWatchingIfNeeded() async {
        guard currentProfile?.isAuthenticated == true else { return }

        do {
            try await BangumiRepository().setSubjectCollectionType(
                subjectID: bgmId,
                type: SubjectCollectionType.watching.rawValue
            )
            await MainActor.run {
                shouldPromptMarkWatchingAfterPlayerExit = false
                showingMarkWatchingPrompt = false
                detailRefreshToken += 1
            }
        } catch {
            print("Failed to mark subject as watching: \(error)")
        }
    }

    private func refreshBangumiCollectionStates() async {
        let bgmRepo = BangumiRepository()

        do {
            let collection = try await bgmRepo.currentUserCollection(
                subjectID: bgmId
            )
            await MainActor.run {
                subjectCollectionType = collection?.type
                didLoadSubjectCollectionState = true
            }
        } catch {
            print("Failed to load user subject collection: \(error)")
            await MainActor.run {
                subjectCollectionType = nil
                didLoadSubjectCollectionState = true
            }
        }

        do {
            let collections = try await bgmRepo.fetchUserEpisodeCollections(
                subjectID: bgmId
            )
            await MainActor.run {
                userEpisodeCollectionTypesByEpisodeID = Dictionary(
                    uniqueKeysWithValues: collections.map { ($0.episode.id, $0.type) }
                )
                rebuildWatchCaches()
            }
        } catch {
            print("Failed to load user episode collections: \(error)")
        }
    }

    private func updateSubjectCollection(_ collectionType: SubjectCollectionType) async {
        guard currentProfile?.isAuthenticated == true else { return }

        let repository = BangumiRepository()

        do {
            try await repository.setSubjectCollectionType(
                subjectID: bgmId,
                type: collectionType.rawValue
            )

            await refreshBangumiCollectionStates()
            await MainActor.run {
                shouldPromptMarkWatchingAfterPlayerExit = false
                showingMarkWatchingPrompt = false
                detailRefreshToken += 1
            }
        } catch {
            print("Failed to update subject collection: \(error)")
        }
    }

    private func loadLocalResumeSeconds(for episode: BgmEpisodeInfo) async -> Int? {
        if let playheadSeconds = localResumeSecondsByEpisodeID[episode.id], playheadSeconds > 0 {
            return playheadSeconds
        }
        guard let bgmUserID = currentProfile?.effectiveBgmUserID else { return nil }
        do {
            let localState = try await AniTVDatabase.localEpisodeWatchState(
                bgmUserID: bgmUserID,
                episodeID: episode.id,
                in: database
            )
            guard let playheadSeconds = localState?.playheadSeconds, playheadSeconds > 0 else {
                return nil
            }
            await MainActor.run {
                localResumeSecondsByEpisodeID[episode.id] = playheadSeconds
                rebuildWatchCaches()
            }
            return playheadSeconds
        } catch {
            print("Failed to load local episode watch state: \(error)")
            return nil
        }
    }

    private func effectiveIsWatched(for episode: BgmEpisodeInfo) -> Bool {
        if let localResumeSeconds = localResumeSecondsByEpisodeID[episode.id], localResumeSeconds > 0 {
            return false
        }
        return cachedWatchedEpisodeIDs.contains(episode.id)
    }

    // MARK: - Derived Metadata Cache Builders

    private func rebuildSubjectCaches() {
        cachedInfoItems = AnimeDetailMetadataBuilder.buildInfoItems(
            subject: subject,
            episodesCount: episodes.count
        )
        cachedTagGroups = AnimeDetailMetadataBuilder.buildTagGroups(subject: subject)
        cachedHeroCategoryLine = AnimeDetailMetadataBuilder.heroCategoryAndGenresText(subject: subject)
    }

    private func rebuildEpisodeCaches() {
        cachedEpisodeIDs = episodes.map(\.id)
        cachedHasNewEpisodeBadge = AnimeDetailMetadataBuilder.hasNewEpisodeBadge(episodes: episodes)

        var texts: [Int: EpisodeDisplayText] = [:]
        texts.reserveCapacity(episodes.count)
        for episode in episodes {
            let value = episode.ep > 0 ? episode.ep : episode.sort
            let epNum = value.rounded() == value ? String(Int(value)) : String(value)
            let cnTitle = episode.nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawTitle = episode.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = cnTitle.isEmpty ? rawTitle : cnTitle
            let titleLine = resolvedTitle.isEmpty ? "第 \(epNum) 集" : "第 \(epNum) 集：\(resolvedTitle)"

            let rawSynopsis = AnimeDetailMetadataBuilder.cleanedEpisodeSynopsis(episode.desc)
            let rawDate = AnimeDetailMetadataBuilder.formatEpisodeAirdate(episode.airdate)

            texts[episode.id] = EpisodeDisplayText(
                titleLine: titleLine,
                synopsis: rawSynopsis.isEmpty ? " " : rawSynopsis,
                airdate: rawDate.isEmpty ? " " : rawDate
            )
        }
        cachedEpisodeTexts = texts
        rebuildWatchCaches()
        rebuildSubjectCaches()
    }

    private func rebuildWatchCaches() {
        let watched = Set(
            userEpisodeCollectionTypesByEpisodeID.compactMap { episodeID, type in
                type == 2 ? episodeID : nil
            }
        )
        cachedWatchedEpisodeIDs = watched

        let isWatched: (BgmEpisodeInfo) -> Bool = { episode in
            if let localResume = localResumeSecondsByEpisodeID[episode.id], localResume > 0 {
                return false
            }
            return watched.contains(episode.id)
        }

        let hasRecord = episodes.contains(where: isWatched)
        cachedHasWatchedRecord = hasRecord
        cachedAllEpisodesWatched = !episodes.isEmpty && episodes.allSatisfy(isWatched)
        if hasRecord, let firstUnwatched = episodes.first(where: { !isWatched($0) }) {
            cachedFirstUnwatchedEpisode = firstUnwatched
        } else {
            cachedFirstUnwatchedEpisode = episodes.first
        }
    }

    private func rebuildRelatedCaches() {
        cachedRelatedSubjectIDs = relatedSubjects.map(\.id)
    }

    private func rebuildCharacterCaches() {
        cachedDisplayedCharacters = characters
        cachedDisplayedCharacterIDs = characters.map(\.id)
    }

    private func rebuildStaffCaches() {
        cachedDisplayedPersons = persons
        cachedDisplayedPersonKeys = persons.map(\.uniqueKey)
    }

    private func triggerLoadMoreRelatedSubjectsIfNeeded(index: Int) {
        guard AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: index,
            totalLoadedCount: relatedSubjects.count,
            hasMore: hasMoreRelatedSubjects,
            isLoadingMore: isLoadingMoreRelatedSubjects,
            prefetchThreshold: shelfPrefetchThreshold
        ) else {
            return
        }
        Task {
            await loadMoreRelatedSubjects()
        }
    }

    private func triggerLoadMoreCharactersIfNeeded(index: Int) {
        guard AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: index,
            totalLoadedCount: cachedDisplayedCharacters.count,
            hasMore: hasMoreCharacters,
            isLoadingMore: isLoadingMoreCharacters,
            prefetchThreshold: shelfPrefetchThreshold
        ) else {
            return
        }
        Task {
            await loadMoreCharacters()
        }
    }

    private func triggerLoadMoreStaffIfNeeded(index: Int) {
        guard AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: index,
            totalLoadedCount: cachedDisplayedPersons.count,
            hasMore: hasMoreStaff,
            isLoadingMore: isLoadingMoreStaff,
            prefetchThreshold: shelfPrefetchThreshold
        ) else {
            return
        }
        Task {
            await loadMoreStaff()
        }
    }

    private func loadMoreRelatedSubjects() async {
        guard !isLoadingMoreRelatedSubjects, hasMoreRelatedSubjects, relatedSubjectsCursor.hasMore else { return }
        let generation = shelfLoadGeneration
        let cursor = relatedSubjectsCursor
        isLoadingMoreRelatedSubjects = true
        defer {
            if generation == shelfLoadGeneration {
                isLoadingMoreRelatedSubjects = false
            }
        }

        do {
            let batch = try await BangumiRepository().getRelatedSubjectsBatch(
                subjectID: bgmId,
                cursor: cursor,
                pageSize: shelfPageSize
            )

            await MainActor.run {
                guard generation == shelfLoadGeneration else { return }
                relatedSubjects.append(contentsOf: batch.items)
                relatedSubjectsCursor = batch.nextCursor
                hasMoreRelatedSubjects = batch.nextCursor.hasMore
                rebuildRelatedCaches()
            }
        } catch {
            print("Failed to load more related subjects: \(error)")
        }
    }

    private func loadMoreCharacters() async {
        guard !isLoadingMoreCharacters, hasMoreCharacters else { return }
        let generation = shelfLoadGeneration
        isLoadingMoreCharacters = true
        defer {
            if generation == shelfLoadGeneration {
                isLoadingMoreCharacters = false
            }
        }

        do {
            let requestOffset = charactersNextOffset
            let response = try await BangumiRepository().getSubjectCharacters(
                subjectID: bgmId,
                limit: shelfPageSize,
                offset: requestOffset
            )

            await MainActor.run {
                guard generation == shelfLoadGeneration else { return }
                characters.append(contentsOf: response.data)
                charactersNextOffset = requestOffset + response.data.count
                charactersTotal = max(charactersTotal, response.total)
                hasMoreCharacters = !response.data.isEmpty && charactersNextOffset < charactersTotal
                rebuildCharacterCaches()
            }
        } catch {
            print("Failed to load more characters: \(error)")
        }
    }

    private func loadMoreStaff() async {
        guard !isLoadingMoreStaff, hasMoreStaff else { return }
        let generation = shelfLoadGeneration
        isLoadingMoreStaff = true
        defer {
            if generation == shelfLoadGeneration {
                isLoadingMoreStaff = false
            }
        }

        do {
            var remainingAttempts = 3
            var appendedAny = false

            while remainingAttempts > 0 && hasMoreStaff && !appendedAny {
                remainingAttempts -= 1
                let requestOffset = staffNextOffset
                let response = try await BangumiRepository().getSubjectPersons(
                    subjectID: bgmId,
                    limit: shelfPageSize,
                    offset: requestOffset
                )

                await MainActor.run {
                    guard generation == shelfLoadGeneration else { return }
                    if !response.persons.isEmpty {
                        persons.append(contentsOf: response.persons)
                        appendedAny = true
                    }
                    staffNextOffset = requestOffset + response.rawCount
                    staffTotal = max(staffTotal, response.total)
                    hasMoreStaff = response.rawCount > 0 && staffNextOffset < staffTotal
                    rebuildStaffCaches()
                }
                guard generation == shelfLoadGeneration else { return }
            }
        } catch {
            print("Failed to load more staff: \(error)")
        }
    }

    private func loadMoreComments() async {
        guard !isLoadingMoreComments, hasMoreComments else { return }
        isLoadingMoreComments = true
        defer { isLoadingMoreComments = false }

        do {
            var remainingAttempts = 3
            var appendedAny = false

            while remainingAttempts > 0 && hasMoreComments && !appendedAny {
                remainingAttempts -= 1
                let requestOffset = commentsNextOffset
                let response = try await BangumiRepository().getSubjectComments(
                    subjectID: bgmId,
                    limit: 20,
                    offset: requestOffset
                )
                let batch = response.data
                    .filter { !$0.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    .sorted { $0.updatedAt > $1.updatedAt }

                await MainActor.run {
                    commentsNextOffset = requestOffset + response.data.count
                    commentsTotal = max(commentsTotal, response.total)
                    hasMoreComments = !response.data.isEmpty && commentsNextOffset < commentsTotal

                    var existing = Set(comments.map(\.id))
                    for item in batch where existing.insert(item.id).inserted {
                        comments.append(item)
                        appendedAny = true
                    }
                }
            }
        } catch {
            print("Failed to load more comments: \(error)")
        }
    }
}

private extension SubjectCollectionType {
    var title: String {
        switch self {
        case .wish:
            return "想看"
        case .collected:
            return "看过"
        case .watching:
            return "在看"
        case .onHold:
            return "搁置"
        case .dropped:
            return "抛弃"
        }
    }

    var systemImage: String {
        switch self {
        case .wish:
            return "calendar.badge.plus"
        case .collected:
            return "checkmark.circle"
        case .watching:
            return "livephoto.play"
        case .onHold:
            return "clock.badge.questionmark"
        case .dropped:
            return "slash.circle"
        }
    }
}

extension SelectorMediaSourceArguments {
    static var mock: SelectorMediaSourceArguments {
        let json = #"""
{
  "name": "omofun111",
  "description": "直连，来自omofun动漫视频网，导航：https://enlienli.link/",
  "iconUrl": "https://enlienli.link/upload/mxprocms/20230707-1/49f4b8a7fd5cbf77ffcfa7a52e755675.gif",
  "searchConfig": {
    "searchUrl": "https://enlienli.link/vod/search.html?wd={keyword}",
    "searchUseOnlyFirstWord": true,
    "subjectFormatId": "a",
    "selectorSubjectFormatA": {
      "selectLists": ".module-card-item>.module-card-item-info>.module-card-item-title>a",
      "preferShorterName": false
    },
    "channelFormatId": "index-grouped",
    "selectorChannelFormatFlattened": {
      "selectChannelNames": "div>div>div>div>div>div.module-tab-items-box>.module-tab-item>span",
      "matchChannelName": "(?!高清线路3)",
      "selectEpisodeLists": ".module-play-list-content",
      "selectEpisodesFromList": "a",
      "selectEpisodeLinksFromList": "",
      "matchEpisodeSortFromName": "第\\s*(?<ep>.+)\\s*[话集]"
    },
    "defaultResolution": "1080P",
    "defaultSubtitleLanguage": "CHS",
    "onlySupportsPlayers": [],
    "selectMedia": {
      "distinguishSubjectName": true,
      "distinguishChannelName": true
    },
    "matchVideo": {
      "enableNestedUrl": true,
      "matchNestedUrl": "$^",
      "matchVideoUrl": "(^http(s)?:\\/\\/(?!.*http).+\\.(mp4|m3u8|flv|mkv))|(url=(?<v>http(s)?:\\/\\/.+\\.(mp4|m3u8|flv|mkv)))|(^http(s)?:\\/\\/(?!.*http).+(sign\\.bytetos|sign\\.byteimg|mcloud\\.139|cloudflarestorage|tos-cn)\\.com(?!.*\\.ts).+(-expires|-signature))|((bilivideo|akamaized|szbdyd)\\.com(?!.*\\.ts))|(\\/video\\/tos\\/alisg\\/)|(\\/video\\/.*mime_type=video)",
      "cookies": "",
      "addHeadersToVideo": {
        "referer": "",
        "userAgent":""
      }
    }
  },
  "tier": 0
}
"""#.data(using: .utf8)!

        return try! JSONDecoder().decode(SelectorMediaSourceArguments.self, from: json)
    }
}

struct AnimeDetailView_Previews: PreviewProvider {
    static var previews: some View {
        AnimeDetailView(bgmId: 515759, openEpisodePlayer: { _, _, _, _ in })
            .previewDevice("Apple TV 4K (3rd generation)")
    }
}

private enum AnimeDetailImageCache {
    private static var didConfigure = false

    static func configureIfNeeded() {
        guard !didConfigure else { return }
        didConfigure = true

        let costLimit = ImageCache.default.memoryStorage.config.totalCostLimit
        if costLimit == 0 || costLimit > 160 * 1024 * 1024 {
            ImageCache.default.memoryStorage.config.totalCostLimit = 120 * 1024 * 1024
        }
        let countLimit = ImageCache.default.memoryStorage.config.countLimit
        if countLimit == Int.max || countLimit > 220 {
            ImageCache.default.memoryStorage.config.countLimit = 180
        }
    }
}

private struct VerticalScrollViewInteractionBridge: UIViewRepresentable {
    let isEnabled: Bool

    func makeUIView(context: Context) -> InteractionBridgeView {
        let view = InteractionBridgeView()
        view.isHidden = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.isInteractionEnabledForScrollView = isEnabled
        return view
    }

    func updateUIView(_ uiView: InteractionBridgeView, context: Context) {
        uiView.isInteractionEnabledForScrollView = isEnabled
        uiView.applyInteractionState()
    }
}

private final class InteractionBridgeView: UIView {
    var isInteractionEnabledForScrollView: Bool = true {
        didSet {
            applyInteractionState()
        }
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        applyInteractionState()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyInteractionState()
    }

    func applyInteractionState() {
        if let scrollView = enclosingScrollView {
            if scrollView.isUserInteractionEnabled != isInteractionEnabledForScrollView {
                scrollView.isUserInteractionEnabled = isInteractionEnabledForScrollView
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, let scrollView = self.enclosingScrollView else { return }
                if scrollView.isUserInteractionEnabled != self.isInteractionEnabledForScrollView {
                    scrollView.isUserInteractionEnabled = self.isInteractionEnabledForScrollView
                }
            }
        }
    }

    private var enclosingScrollView: UIScrollView? {
        var current = superview
        while let view = current {
            if let scrollView = view as? UIScrollView {
                return scrollView
            }
            current = view.superview
        }
        return nil
    }
}
