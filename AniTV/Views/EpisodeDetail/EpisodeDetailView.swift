//
//  EpisodeDetailView.swift
//  AniTV
//
//  Created by Codex on 2026/12/26.
//

import SwiftUI
import UIKit
import Kingfisher
import SQLiteData

struct EpisodeDetailView: View {
    let route: EpisodeDetailRoute
    let playerDismissRefreshToken: Int
    let onWatchStateChanged: () -> Void
    let openEpisodePlayer: ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void

    @Dependency(\.defaultDatabase) private var database

    @State private var episode: BgmEpisodeInfo
    @State private var comments: [BgmEpisodeCommentDTO] = []
    @State private var commentsTotal: Int = 0
    @State private var isRemoteWatched: Bool
    @State private var localResumeSeconds: Int
    @State private var subjectCollectionType: Int?
    @State private var currentProfile: UserProfile?
    @State private var isUpdatingWatchStatus = false
    @State private var cachedInfoItems: [DetailInfoRowItem]

    @State private var showingFullInfo = false
    @State private var showingResumePrompt = false
    @State private var selectedCommentForSheet: BgmEpisodeCommentDTO?
    @State private var showingAllCommentsSheet = false
    @State private var detailRefreshToken = 1

    @State private var stage: DetailStage = .hero
    @State private var verticalScrollPosition = ScrollPosition(edge: .top)
    @State private var stageFocusTask: Task<Void, Never>?
    @State private var hasAppearedOnce = false
    @State private var lastHeroFocusField: HeroFocusField = .playButton
    @State private var lastDetailFocusTarget: DetailFocusTarget?
    @State private var isCommentsTitleLifted = false

    @FocusState private var focusedHeroField: HeroFocusField?
    @FocusState private var focusedCommentID: CommentShelfItemID?
    @FocusState private var isFooterFocused: Bool
    @Namespace private var heroFocusNamespace
    @Namespace private var detailFocusNamespace

    private enum DetailStage: Equatable {
        case hero
        case detail
    }

    private enum HeroFocusField: Hashable {
        case playButton
        case watchedButton
        case infoButton
    }

    private enum CommentShelfItemID: Hashable {
        case comment(Int)
        case allComments
    }

    private enum DetailFocusTarget: Equatable {
        case comment(CommentShelfItemID)
        case footer
    }

    private var stageTransitionAnimation: Animation {
        .spring(response: 0.46, dampingFraction: 0.90)
    }

    private var backdropResolution: EpisodeBackdropResolution {
        EpisodeDetailMetadataBuilder.resolveBackdrop(
            stillURL: route.stillURL,
            subjectBackdropURL: route.subjectBackdropURL,
            bgmPosterURL: route.bgmPosterURL
        )
    }

    private var displayTitle: String {
        EpisodeDetailMetadataBuilder.episodeDisplayTitle(episode: episode)
    }

    private var originalSubtitle: String? {
        let raw = episode.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw != displayTitle else { return nil }
        return raw
    }

    private var heroSynopsis: String {
        EpisodeDetailMetadataBuilder.heroSynopsis(from: episode.desc)
    }

    private var fullSynopsis: String {
        EpisodeDetailMetadataBuilder.fullSynopsis(from: episode.desc)
    }

    private var effectiveIsWatched: Bool {
        EpisodeDetailMetadataBuilder.isEffectivelyWatched(
            isRemoteWatched: isRemoteWatched,
            localResumeSeconds: localResumeSeconds
        )
    }

    private var playButtonTitle: String {
        EpisodeDetailMetadataBuilder.playButtonTitle(localResumeSeconds: localResumeSeconds)
    }

    private var effectiveCommentsTotal: Int {
        max(commentsTotal, comments.count)
    }

    private var hasLowerDetailContent: Bool {
        !comments.isEmpty || !cachedInfoItems.isEmpty
    }

    private var isAnyDetailItemFocused: Bool {
        focusedCommentID != nil || isFooterFocused
    }

    init(
        route: EpisodeDetailRoute,
        playerDismissRefreshToken: Int = 0,
        onWatchStateChanged: @escaping () -> Void = {},
        openEpisodePlayer: @escaping ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void = { _, _, _, _ in }
    ) {
        self.route = route
        self.playerDismissRefreshToken = playerDismissRefreshToken
        self.onWatchStateChanged = onWatchStateChanged
        self.openEpisodePlayer = openEpisodePlayer

        let initialEpisode = route.episodes.first(where: { $0.id == route.episodeID })
            ?? BgmEpisodeInfo(
                id: route.episodeID,
                subjectId: 0,
                type: 0,
                ep: 0,
                sort: 0,
                name: "",
                nameCN: "",
                duration: "",
                durationSeconds: 0,
                airdate: "",
                comment: 0,
                desc: "",
                disc: 0
            )
        _episode = State(initialValue: initialEpisode)
        _commentsTotal = State(initialValue: initialEpisode.comment)
        _isRemoteWatched = State(initialValue: route.isInitiallyWatched)
        _localResumeSeconds = State(initialValue: route.initialLocalResumeSeconds)
        _subjectCollectionType = State(initialValue: route.subjectCollectionType)
        _cachedInfoItems = State(
            initialValue: EpisodeDetailMetadataBuilder.buildInfoItems(
                episode: initialEpisode,
                inheritedItems: route.inheritedInfoItems
            )
        )
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            // Layer 1: GPU 缓存双层背景（单集剧照 → 剧集 Backdrop → BGM 海报裁切）
            GeometryReader { proxy in
                let resolution = backdropResolution
                ZStack {
                    KFImage(resolution.url)
                        .setProcessor(resolution.needsBGMCrop ? BGMBackdropCropProcessor.default : DefaultImageProcessor.default)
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

                    KFImage(resolution.url)
                        .setProcessor(resolution.needsBGMCrop ? BGMBackdropCropProcessor.default : DefaultImageProcessor.default)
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
                        .id(resolution.url)
                        .drawingGroup()
                        .opacity(stage == .detail ? 1 : 0)
                        .animation(stageTransitionAnimation, value: stage)
                }
            }
            .ignoresSafeArea()

            // Layer 2: 两段式独立舞台（首屏不露出下翻卡片）
            GeometryReader { screenProxy in
                let screenHeight = screenProxy.size.height

                ZStack(alignment: .top) {
                    detailScrollView(screenWidth: screenProxy.size.width, screenHeight: screenHeight)
                        .offset(y: stage == .detail ? 0 : screenHeight)
                        .animation(stageTransitionAnimation, value: stage)

                    heroSection(height: screenHeight)
                        .offset(y: stage == .hero ? 0 : -screenHeight)
                        .opacity(stage == .hero ? 1 : 0)
                        .animation(stageTransitionAnimation, value: stage)
                        .disabled(stage != .hero)
                        .allowsHitTesting(stage == .hero)
                }
            }
            .ignoresSafeArea()
        }
        .onAppear {
            if !hasAppearedOnce {
                hasAppearedOnce = true
                stage = .hero
                verticalScrollPosition.scrollTo(y: 0)
                scheduleHeroFocus()
            } else {
                restoreFocusAfterReturn()
            }
        }
        .onDisappear {
            stageFocusTask?.cancel()
        }
        .onChange(of: focusedHeroField) { _, newField in
            if let newField {
                lastHeroFocusField = newField
                isCommentsTitleLifted = false
            }
        }
        .onChange(of: isFooterFocused) { _, isFocused in
            if isFocused {
                lastDetailFocusTarget = .footer
                isCommentsTitleLifted = false
            }
        }
        .onChange(of: playerDismissRefreshToken) { _, refreshToken in
            guard refreshToken > 0 else { return }
            detailRefreshToken += 1
        }
        .task(id: detailRefreshToken) {
            await loadData()
        }
        .sheet(isPresented: $showingFullInfo) {
            DetailFullInfoSheetView(
                title: displayTitle,
                subtitle: originalSubtitle,
                bodyText: fullSynopsis
            ) {
                showingFullInfo = false
            }
        }
        .sheet(item: $selectedCommentForSheet) { comment in
            CharacterCommentReaderSheet(comment: comment) {
                selectedCommentForSheet = nil
            }
        }
        .sheet(isPresented: $showingAllCommentsSheet) {
            CharacterAllCommentsSheet(
                comments: comments,
                totalCount: effectiveCommentsTotal
            ) {
                showingAllCommentsSheet = false
            }
        }
        .confirmationDialog(
            "检测到本地播放记录",
            isPresented: $showingResumePrompt,
            titleVisibility: .visible
        ) {
            Button("继续播放") {
                let resumeSeconds = localResumeSeconds
                openEpisodePlayer(route.episodes, episode, route.sessionTitle, resumeSeconds > 0 ? resumeSeconds : nil)
            }

            Button("从头开始") {
                openEpisodePlayer(route.episodes, episode, route.sessionTitle, nil)
            }

            Button("取消", role: .cancel) {}
        } message: {
            Text("第 \(EpisodeDetailMetadataBuilder.formattedEpisodeNumber(for: episode)) 集存在本地播放记录，是否继续播放？")
        }
    }

    // MARK: - Hero Section

    private func heroSection(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 24)

            VStack(alignment: .leading, spacing: 14) {
                Text(route.sessionTitle)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                    .accessibilityIdentifier("episode_detail_session_title")

                Text(displayTitle)
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 3)
                    .accessibilityIdentifier("episode_detail_hero_title")

                if !route.heroCategoryLine.isEmpty {
                    Text(route.heroCategoryLine)
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }

                Text(heroSynopsis)
                    .font(.system(size: 23))
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(2...4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: 1180, alignment: .leading)

                heroActionButtons
                    .padding(.top, 10)
            }
            .padding(.horizontal, 80)
            .padding(.bottom, 84)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .bottomLeading)
        .focusScope(heroFocusNamespace)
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
            .accessibilityIdentifier("episode_detail_play_button")
            .prefersDefaultFocus(lastHeroFocusField == .playButton, in: heroFocusNamespace)
            .focused($focusedHeroField, equals: .playButton)
            .onMoveCommand { direction in
                if direction == .down {
                    enterDetailStage()
                }
            }

            Button(action: handleWatchedToggleTap) {
                Image(systemName: EpisodeDetailMetadataBuilder.watchedButtonSystemImage(isEffectivelyWatched: effectiveIsWatched))
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .padding(10)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(isUpdatingWatchStatus)
            .accessibilityLabel(effectiveIsWatched ? "标记为未观看" : "标记为已观看")
            .accessibilityIdentifier("episode_detail_watched_button")
            .prefersDefaultFocus(lastHeroFocusField == .watchedButton, in: heroFocusNamespace)
            .focused($focusedHeroField, equals: .watchedButton)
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
            .accessibilityIdentifier("episode_detail_info_button")
            .prefersDefaultFocus(lastHeroFocusField == .infoButton, in: heroFocusNamespace)
            .focused($focusedHeroField, equals: .infoButton)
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

    // MARK: - Detail Section

    private func detailScrollView(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(displayTitle)
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 120)
                    .shadow(color: .black.opacity(0.6), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: .infinity)
                    .frame(height: 160, alignment: .center)
                    .opacity(stage == .detail ? 1 : 0)
                    .animation(stageTransitionAnimation, value: stage)
                    .accessibilityIdentifier("episode_detail_scrolled_header")

                if !comments.isEmpty {
                    commentsSection(screenWidth: screenWidth)
                        .padding(.bottom, cachedInfoItems.isEmpty ? 44 : 56)
                }

                if !cachedInfoItems.isEmpty {
                    footerInfoSection(availableWidth: max(960, screenWidth - 120))
                }
            }
            .frame(minHeight: screenHeight, alignment: .top)
            .background(EpisodeVerticalScrollInteractionBridge(isEnabled: stage == .detail))
        }
        .scrollPosition($verticalScrollPosition)
        .focusScope(detailFocusNamespace)
    }

    private func commentsSection(screenWidth: CGFloat) -> some View {
        let layout = CharacterDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: comments,
            totalCount: effectiveCommentsTotal,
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

                if effectiveCommentsTotal > 0 {
                    Text("\(effectiveCommentsTotal)条评价")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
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
                        accessibilityID: "episode_detail_comment_card_\(index)"
                    ) {
                        selectedCommentForSheet = item
                    }
                    .prefersDefaultFocus(index == 0, in: detailFocusNamespace)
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
                        accessibilityID: "episode_detail_comments_all_button"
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
                    lastDetailFocusTarget = .comment(newID)
                }
                let shouldLift = (newID != nil && newID == firstCommentFocusID)
                if isCommentsTitleLifted != shouldLift {
                    isCommentsTitleLifted = shouldLift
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

    private func footerInfoSection(availableWidth: CGFloat) -> some View {
        let columnWidth = floor(max(900, availableWidth) / 3)

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 26) {
                Text("信息")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 22) {
                    ForEach(cachedInfoItems) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.title)
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(.white.opacity(0.5))

                            Text(row.value)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(20)
            .frame(width: columnWidth, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(isFooterFocused ? 0.06 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(isFooterFocused ? 0.18 : 0), lineWidth: 1)
            )
            .focusable(true)
            .prefersDefaultFocus(comments.isEmpty, in: detailFocusNamespace)
            .focused($isFooterFocused)
            .onMoveCommand { direction in
                if direction == .up, comments.isEmpty {
                    returnToHeroStage()
                }
            }
            .animation(.easeInOut(duration: 0.18), value: isFooterFocused)
        }
        .padding(.horizontal, 60)
        .padding(.top, 52)
        .padding(.bottom, 84)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.04, green: 0.04, blue: 0.05).opacity(0.72))
        .overlay(alignment: .top) {
            Color.white.opacity(0.08)
                .frame(height: 1)
        }
        .focusSection()
    }

    // MARK: - Vertical Stage & Focus Management

    private func enterDetailStage() {
        guard stage == .hero, hasLowerDetailContent else { return }
        stageFocusTask?.cancel()
        if let currentField = focusedHeroField {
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
            for delayMs in [60, 100, 160, 180] {
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, stage == .detail else { return }
                if !isAnyDetailItemFocused {
                    focusTopmostDetailItem()
                }
            }
        }
    }

    private func returnToHeroStage() {
        guard stage == .detail else { return }
        stageFocusTask?.cancel()
        isCommentsTitleLifted = false
        verticalScrollPosition.scrollTo(y: 0)
        focusedCommentID = nil
        isFooterFocused = false
        withAnimation(stageTransitionAnimation) {
            stage = .hero
        }
        scheduleHeroFocus()
    }

    private func scheduleHeroFocus() {
        stageFocusTask?.cancel()
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, stage == .hero else { return }
            focusedHeroField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, stage == .hero, focusedHeroField == nil else { return }
            focusedHeroField = lastHeroFocusField
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, stage == .hero, focusedHeroField == nil else { return }
            focusedHeroField = lastHeroFocusField
        }
    }

    private func restoreFocusAfterReturn() {
        stageFocusTask?.cancel()
        stageFocusTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            switch stage {
            case .hero:
                focusedHeroField = lastHeroFocusField
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled, stage == .hero, focusedHeroField == nil else { return }
                focusedHeroField = lastHeroFocusField
            case .detail:
                switch lastDetailFocusTarget {
                case .comment(let id) where !comments.isEmpty:
                    focusedCommentID = id
                case .footer where !cachedInfoItems.isEmpty:
                    isFooterFocused = true
                default:
                    focusTopmostDetailItem()
                }
            }
        }
    }

    private func focusTopmostDetailItem() {
        if let firstComment = comments.first {
            focusedCommentID = .comment(firstComment.id)
        } else if !cachedInfoItems.isEmpty {
            isFooterFocused = true
        }
    }

    // MARK: - Actions & Data Loading

    private func handlePlayButtonTap() {
        if localResumeSeconds > 0 {
            showingResumePrompt = true
        } else {
            openEpisodePlayer(route.episodes, episode, route.sessionTitle, nil)
        }
    }

    private func handleWatchedToggleTap() {
        Task {
            await toggleEpisodeWatchStatus()
        }
    }

    private func loadData() async {
        let repository = BangumiRepository()
        let preservedEp = episode.ep
        let targetEpisodeID = route.episodeID

        var loadedProfile: UserProfile?
        if let profile = try? await AniTVDatabase.currentUserProfile(in: database) {
            loadedProfile = profile
            await MainActor.run {
                currentProfile = profile
            }
        }

        if let bgmUserID = loadedProfile?.isAuthenticated == true ? loadedProfile?.effectiveBgmUserID : nil {
            if let localState = try? await AniTVDatabase.localEpisodeWatchState(
                bgmUserID: bgmUserID,
                episodeID: targetEpisodeID,
                in: database
            ) {
                await MainActor.run {
                    localResumeSeconds = max(0, localState.playheadSeconds)
                }
            } else {
                await MainActor.run {
                    localResumeSeconds = 0
                }
            }
        } else {
            await MainActor.run {
                localResumeSeconds = 0
                isRemoteWatched = false
            }
        }

        let episodeTask = Task {
            do {
                let remoteDTO = try await repository.getEpisode(episodeID: targetEpisodeID)
                let updatedEpisode = remoteDTO.toEpisodeInfo(ep: preservedEp > 0 ? preservedEp : nil)
                let remoteStatus = remoteDTO.collection?.status
                let infoItems = EpisodeDetailMetadataBuilder.buildInfoItems(
                    episode: updatedEpisode,
                    inheritedItems: route.inheritedInfoItems
                )
                let isAuthenticated = (loadedProfile?.isAuthenticated == true)
                await MainActor.run {
                    episode = updatedEpisode
                    cachedInfoItems = infoItems
                    if updatedEpisode.comment > 0 {
                        commentsTotal = updatedEpisode.comment
                    }
                    if isAuthenticated {
                        isRemoteWatched = (remoteStatus == 2)
                    }
                }
            } catch {
                print("[EpisodeDetailView] Failed to load episode \(targetEpisodeID): \(error)")
            }
        }

        let commentsTask = Task {
            do {
                let fetched = try await repository.getEpisodeComments(episodeID: targetEpisodeID)
                let prepared = CharacterDetailMetadataBuilder.prepareComments(fetched)
                await MainActor.run {
                    comments = prepared
                    if prepared.count > commentsTotal {
                        commentsTotal = prepared.count
                    }
                }
            } catch {
                print("[EpisodeDetailView] Failed to load comments for episode \(targetEpisodeID): \(error)")
            }
        }

        await episodeTask.value
        await commentsTask.value
    }

    private func toggleEpisodeWatchStatus() async {
        guard currentProfile?.isAuthenticated == true, !isUpdatingWatchStatus else { return }
        isUpdatingWatchStatus = true
        defer { isUpdatingWatchStatus = false }

        let bgmUserID = currentProfile?.effectiveBgmUserID
        let shouldMarkWatched = !effectiveIsWatched
        let repository = BangumiRepository()
        let subjectID = episode.subjectId > 0 ? episode.subjectId : (route.episodes.first?.subjectId ?? 0)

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

            var nextSubjectCollectionType = subjectCollectionType
            if subjectID > 0 {
                if shouldMarkWatched {
                    let remoteCollections = (try? await repository.fetchUserEpisodeCollections(subjectID: subjectID)) ?? []
                    let remoteWatchedIDs = Set(remoteCollections.filter { $0.type == 2 }.map(\.episode.id))
                    let didFinishAllEpisodes = !route.episodes.isEmpty && route.episodes.allSatisfy { candidate in
                        candidate.id == episode.id || remoteWatchedIDs.contains(candidate.id)
                    }
                    let targetType = didFinishAllEpisodes
                        ? SubjectCollectionType.collected.rawValue
                        : SubjectCollectionType.watching.rawValue
                    if subjectCollectionType != targetType {
                        try await repository.setSubjectCollectionType(subjectID: subjectID, type: targetType)
                        nextSubjectCollectionType = targetType
                    }
                } else if subjectCollectionType == SubjectCollectionType.collected.rawValue {
                    try await repository.setSubjectCollectionType(
                        subjectID: subjectID,
                        type: SubjectCollectionType.watching.rawValue
                    )
                    nextSubjectCollectionType = SubjectCollectionType.watching.rawValue
                }
            }

            await MainActor.run {
                isRemoteWatched = shouldMarkWatched
                localResumeSeconds = 0
                subjectCollectionType = nextSubjectCollectionType
                onWatchStateChanged()
            }
        } catch {
            print("[EpisodeDetailView] Failed to update episode watch status: \(error)")
        }
    }
}

private struct EpisodeVerticalScrollInteractionBridge: UIViewRepresentable {
    let isEnabled: Bool

    func makeUIView(context: Context) -> EpisodeInteractionBridgeView {
        let view = EpisodeInteractionBridgeView()
        view.isHidden = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.isInteractionEnabledForScrollView = isEnabled
        return view
    }

    func updateUIView(_ uiView: EpisodeInteractionBridgeView, context: Context) {
        uiView.isInteractionEnabledForScrollView = isEnabled
        uiView.applyInteractionState()
    }
}

private final class EpisodeInteractionBridgeView: UIView {
    var isInteractionEnabledForScrollView: Bool = true {
        didSet { applyInteractionState() }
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
