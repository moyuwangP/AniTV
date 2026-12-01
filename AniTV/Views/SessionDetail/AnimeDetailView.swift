//
//  AnimeDetailView.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/13.
//

import SwiftUI
import Kingfisher
import SQLiteData

struct AnimeDetailView: View {
    let bgmId: Int
    let openAnimeDetail: (Int) -> Void
    let openEpisodePlayer: ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void
    let playerDismissRefreshToken: Int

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
    @State private var relatedSubjects: [BgmRelatedSubjectDTO] = []
    @State private var characters: [BgmRelatedCharacterDTO] = []
    @State private var persons: [BgmRelatedPersonDTO] = []
    @State private var comments: [BgmSubjectCommentDTO] = []
    @State private var commentsTotal: Int = 0
    @State private var isLoadingMoreComments = false
    @State private var selectedCommentForSheet: BgmSubjectCommentDTO?

    @FocusState private var focusedField: HeroFocusField?
    @FocusState private var focusedEpisodeID: Int?
    @FocusState private var focusedRelatedSubjectID: Int?
    @FocusState private var focusedCharacterID: Int?
    @FocusState private var focusedStaffKey: String?
    @FocusState private var focusedCommentID: CommentShelfItemID?
    @FocusState private var isFooterFocused: Bool
    @Namespace private var focusNamespace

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

    @State private var scrolledCommentID: CommentShelfItemID?
    @State private var manualLeadingCommentID: CommentShelfItemID?
    @State private var isCommentsTitleLifted: Bool = false

    @State private var scrollOffset: CGFloat = 0

    private enum HeroFocusField: Hashable {
        case playButton
        case collectionButton
        case infoButton
    }

    private enum CommentShelfItemID: Hashable {
        case comment(Int)
        case loadMore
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
        openAnimeDetail: @escaping (Int) -> Void = { _ in },
        openEpisodePlayer: @escaping ([BgmEpisodeInfo], BgmEpisodeInfo, String, Int?) -> Void = { _, _, _, _ in }
    ) {
        self.bgmId = bgmId
        self.playerDismissRefreshToken = playerDismissRefreshToken
        self.openAnimeDetail = openAnimeDetail
        self.openEpisodePlayer = openEpisodePlayer
    }

    var body: some View {
        let blurProgress = min(max(scrollOffset / 260, 0), 1)
        let episodeHeaderOpacity = min(max((scrollOffset - 40) / 100, 0), 1)
        let centeredLogoIn = min(max((scrollOffset - 120) / 160, 0), 1)
        let centeredLogoOut = 1 - min(max((scrollOffset - 620) / 180, 0), 1)
        let centeredLogoOpacity = centeredLogoIn * centeredLogoOut

        ZStack {
            // Layer 1: 沉浸式全屏背景图 + 滚动驱动模糊与暗雾遮罩
            GeometryReader { proxy in
                KFImage(backdropURL)
                    .setProcessor(isBackdropTMDB ? DefaultImageProcessor.default : BGMBackdropCropProcessor.default)
                    .resizable()
                    .placeholder {
                        Color.gray.opacity(0.25)
                    }
                    .aspectRatio(contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(1 + blurProgress * 0.06)
                    .blur(radius: blurProgress * 44)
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
                        .opacity(1 - blurProgress * 0.5)
                    }
                    .overlay {
                        Color(white: 0.22)
                            .opacity(blurProgress * 0.62)
                    }
            }
            .ignoresSafeArea()

            // Layer 2: 垂直内容流
            GeometryReader { screenProxy in
                let heroHeight = max(840, screenProxy.size.height - 130)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 44) {
                        // A. 首屏 Hero 区域
                        heroSection(height: heroHeight)

                        // B. 剧集列表
                        if isEpisodesLoading || !episodes.isEmpty {
                            episodesSection(headerOpacity: episodeHeaderOpacity)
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
                            commentsSection
                        }

                        // G. 底部深色信息与标签区
                        let infoItems = AnimeDetailMetadataBuilder.buildInfoItems(
                            subject: subject,
                            episodesCount: episodes.count
                        )
                        let tagGroups = AnimeDetailMetadataBuilder.buildTagGroups(subject: subject)
                        if !infoItems.isEmpty || !tagGroups.isEmpty {
                            DetailFooterInfoTagsView(
                                infoItems: infoItems,
                                tagGroups: tagGroups
                            )
                            .focused($isFooterFocused)
                            .padding(.top, 12)
                        }
                    }
                }
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    max(0, geometry.contentOffset.y)
                } action: { _, newValue in
                    scrollOffset = newValue
                }
            }
            .ignoresSafeArea()

            // Layer 3: 下翻时顶部居中节目 Logo / 标题过渡
            VStack {
                scrolledCenteredHeaderView
                    .opacity(centeredLogoOpacity)
                    .padding(.top, 24)
                Spacer()
            }
            .allowsHitTesting(false)
            .ignoresSafeArea(edges: .top)
        }
        .onAppear {
            focusedField = .playButton
        }
        .onChange(of: focusedField) { _, newField in
            if newField != nil {
                dropShelfTitles()
            }
        }
        .onChange(of: isFooterFocused) { _, isFocused in
            if isFocused {
                dropShelfTitles()
            }
        }
        .onChange(of: playerDismissRefreshToken) { _, refreshToken in
            guard refreshToken > 0 else { return }
            shouldPromptMarkWatchingAfterPlayerExit = true
            detailRefreshToken += 1
        }
        .task(id: detailRefreshToken) {
            await loadData()
        }
        .sheet(isPresented: $showingFullInfo) {
            fullInfoSheetView
        }
        .sheet(item: $selectedCommentForSheet) { comment in
            DetailCommentReaderSheet(comment: comment) {
                selectedCommentForSheet = nil
            }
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
                    if AnimeDetailMetadataBuilder.hasNewEpisodeBadge(episodes: episodes) {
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

                    let categoryLine = AnimeDetailMetadataBuilder.heroCategoryAndGenresText(subject: subject)
                    if !categoryLine.isEmpty {
                        Text(categoryLine)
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
        .frame(height: height, alignment: .bottomLeading)
        .focusScope(focusNamespace)
        .focusSection()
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
            .prefersDefaultFocus(true, in: focusNamespace)
            .focused($focusedField, equals: .playButton)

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
            .focused($focusedField, equals: .collectionButton)

            Button(action: { showingFullInfo = true }) {
                Image(systemName: "info")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .padding(10)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .focused($focusedField, equals: .infoButton)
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

    private func episodesSection(headerOpacity: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("剧集列表")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .opacity(isShelfTitleLifted ? 1 : headerOpacity)
                .offset(y: isShelfTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isShelfTitleLifted)

            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 28) {
                        if isEpisodesLoading && episodes.isEmpty {
                            ForEach(0..<6, id: \.self) { _ in
                                EpisodeSkeletonCardView()
                            }
                        } else {
                            ForEach(episodes, id: \.id) { episode in
                                EpisodeCardView(
                                    episodeInfo: episode,
                                    sessionTitle: displayName,
                                    stillURL: episodeStills[episode.id],
                                    isWatched: effectiveIsWatched(for: episode),
                                    isFocused: focusedEpisodeID == episode.id,
                                    onOpenPlayer: {
                                        handleEpisodeCardTap(episode)
                                    },
                                    onToggleWatched: {
                                        handleEpisodeWatchToggle(episode)
                                    }
                                )
                                .id(episode.id)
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
                .onChange(of: focusedEpisodeID) { _, newID in
                    if newID != nil {
                        dropShelfTitles(except: .episodes)
                    }
                    updateTitleLiftState(for: newID)
                }
                .onChange(of: firstUnwatchedEpisode?.id) { _, episodeID in
                    guard let episodeID else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        scrollProxy.scrollTo(episodeID, anchor: .leading)
                    }
                }
                .onAppear {
                    guard let episodeID = firstUnwatchedEpisode?.id else { return }
                    DispatchQueue.main.async {
                        scrollProxy.scrollTo(episodeID, anchor: .leading)
                    }
                }
            }
        }
        .focusSection()
    }

    private var relatedSubjectsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("关联条目")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .offset(y: isRelatedTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isRelatedTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 40) {
                    ForEach(relatedSubjects) { item in
                        DetailRelatedSubjectCardView(
                            item: item,
                            isFocused: focusedRelatedSubjectID == item.id
                        ) {
                            guard item.type == 2 else { return }
                            openAnimeDetail(item.id)
                        }
                        .id(item.id)
                        .focused($focusedRelatedSubjectID, equals: item.id)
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
                if newID != nil {
                    dropShelfTitles(except: .related)
                }
                updateRelatedTitleLiftState(for: newID)
            }
        }
        .focusSection()
    }

    private var charactersSection: some View {
        let displayedCharacters = Array(characters.prefix(30))

        return VStack(alignment: .leading, spacing: 6) {
            Text("角色与声优")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .offset(y: isCharactersTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isCharactersTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 50) {
                    ForEach(displayedCharacters) { character in
                        DetailCircularPersonCardView(
                            imageURL: character.images?.preferredURL,
                            primaryText: character.name,
                            secondaryText: character.primaryActorName ?? (character.relation.isEmpty ? nil : character.relation),
                            isFocused: focusedCharacterID == character.id
                        )
                        .id(character.id)
                        .focused($focusedCharacterID, equals: character.id)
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
                updateCharactersTitleLiftState(for: focusedCharacterID, in: displayedCharacters)
            }
            .onChange(of: focusedCharacterID) { _, newID in
                if newID != nil {
                    dropShelfTitles(except: .characters)
                }
                updateCharactersTitleLiftState(for: newID, in: displayedCharacters)
            }
        }
        .focusSection()
    }

    private var staffSection: some View {
        let displayedPersons = Array(dedupedPersons.prefix(30))

        return VStack(alignment: .leading, spacing: 6) {
            Text("制作人员")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 80)
                .offset(y: isStaffTitleLifted ? -16 : 0)
                .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isStaffTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 50) {
                    ForEach(displayedPersons, id: \.uniqueKey) { person in
                        DetailCircularPersonCardView(
                            imageURL: person.images?.preferredURL,
                            primaryText: person.name,
                            secondaryText: person.relation.isEmpty ? nil : person.relation,
                            isFocused: focusedStaffKey == person.uniqueKey
                        )
                        .id(person.uniqueKey)
                        .focused($focusedStaffKey, equals: person.uniqueKey)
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
                updateStaffTitleLiftState(for: focusedStaffKey, in: displayedPersons)
            }
            .onChange(of: focusedStaffKey) { _, newKey in
                if newKey != nil {
                    dropShelfTitles(except: .staff)
                }
                updateStaffTitleLiftState(for: newKey, in: displayedPersons)
            }
        }
        .focusSection()
    }

    private var commentsSection: some View {
        let orderedCommentIDs: [CommentShelfItemID] =
            comments.map { .comment($0.id) } + (comments.count < commentsTotal ? [.loadMore] : [])

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("番剧吐槽")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)

                if commentsTotal > 0 {
                    Text("\(commentsTotal)条评价")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 80)
            .offset(y: isCommentsTitleLifted ? -16 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isCommentsTitleLifted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 30) {
                    ForEach(comments) { item in
                        DetailCommentCardView(comment: item) {
                            selectedCommentForSheet = item
                        }
                        .id(CommentShelfItemID.comment(item.id))
                        .focused($focusedCommentID, equals: .comment(item.id))
                    }

                    if comments.count < commentsTotal {
                        Button {
                            Task {
                                await loadMoreComments()
                            }
                        } label: {
                            VStack(spacing: 12) {
                                if isLoadingMoreComments {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 36, weight: .semibold))
                                    Text("加载更多吐槽")
                                        .font(.headline)
                                }
                            }
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 240, height: 230)
                            .background(Color.white.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.card)
                        .id(CommentShelfItemID.loadMore)
                        .focused($focusedCommentID, equals: .loadMore)
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 26)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollPosition(id: $scrolledCommentID)
            .onChange(of: scrolledCommentID) { _, newScrolledID in
                guard let newScrolledID else { return }
                manualLeadingCommentID = newScrolledID
                updateCommentsTitleLiftState(for: focusedCommentID, orderedIDs: orderedCommentIDs)
            }
            .onChange(of: focusedCommentID) { _, newID in
                if newID != nil {
                    dropShelfTitles(except: .comments)
                }
                updateCommentsTitleLiftState(for: newID, orderedIDs: orderedCommentIDs)
            }
        }
        .focusSection()
    }

    private var fullInfoSheetView: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(displayName)
                    .font(.title.bold())

                if !originalTitle.isEmpty && originalTitle != displayName {
                    Text(originalTitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView {
                Text(infoText)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Spacer()
                Button("关闭") {
                    showingFullInfo = false
                }
                .buttonStyle(.borderedProminent)
                Spacer()
            }
        }
        .padding(60)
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
            orderedIDs: episodes.map(\.id),
            scrolledID: scrolledEpisodeID,
            fallbackLeadingID: firstUnwatchedEpisode?.id,
            manualLeadingID: &manualLeadingEpisodeID,
            isLifted: &isShelfTitleLifted
        )
    }

    private func updateRelatedTitleLiftState(for subjectID: Int?) {
        updateShelfTitleLift(
            for: subjectID,
            orderedIDs: relatedSubjects.map(\.id),
            scrolledID: scrolledRelatedSubjectID,
            fallbackLeadingID: relatedSubjects.first?.id,
            manualLeadingID: &manualLeadingRelatedSubjectID,
            isLifted: &isRelatedTitleLifted
        )
    }

    private func updateCharactersTitleLiftState(
        for characterID: Int?,
        in displayedCharacters: [BgmRelatedCharacterDTO]
    ) {
        updateShelfTitleLift(
            for: characterID,
            orderedIDs: displayedCharacters.map(\.id),
            scrolledID: scrolledCharacterID,
            fallbackLeadingID: displayedCharacters.first?.id,
            manualLeadingID: &manualLeadingCharacterID,
            isLifted: &isCharactersTitleLifted
        )
    }

    private func updateStaffTitleLiftState(
        for personKey: String?,
        in displayedPersons: [BgmRelatedPersonDTO]
    ) {
        updateShelfTitleLift(
            for: personKey,
            orderedIDs: displayedPersons.map(\.uniqueKey),
            scrolledID: scrolledStaffKey,
            fallbackLeadingID: displayedPersons.first?.uniqueKey,
            manualLeadingID: &manualLeadingStaffKey,
            isLifted: &isStaffTitleLifted
        )
    }

    private func updateCommentsTitleLiftState(
        for commentID: CommentShelfItemID?,
        orderedIDs: [CommentShelfItemID]
    ) {
        updateShelfTitleLift(
            for: commentID,
            orderedIDs: orderedIDs,
            scrolledID: scrolledCommentID,
            fallbackLeadingID: orderedIDs.first,
            manualLeadingID: &manualLeadingCommentID,
            isLifted: &isCommentsTitleLifted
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
        Set(
            userEpisodeCollectionTypesByEpisodeID.compactMap { episodeID, type in
                type == 2 ? episodeID : nil
            }
        )
    }

    private var hasWatchedRecord: Bool {
        episodes.contains(where: effectiveIsWatched(for:))
    }

    private var allEpisodesWatched: Bool {
        !episodes.isEmpty && episodes.allSatisfy(effectiveIsWatched(for:))
    }

    private var firstUnwatchedEpisode: BgmEpisodeInfo? {
        if hasWatchedRecord,
           let first = episodes.first(where: { !effectiveIsWatched(for: $0) }) {
            return first
        }
        return episodes.first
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
        await MainActor.run {
            didLoadSubjectCollectionState = false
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

        do {
            let detail = try await bgmRepo.getSubject(subjectID: bgmId)
            await MainActor.run {
                subject = detail
                if let large = detail.images?.large {
                    backdropURL = URL(string: large)
                }
            }

            let tmdbRepo = TMDBRepository()
            let backdrop = await tmdbRepo.getBackdrop(subjectId: bgmId)
            let entry = await TmdbSubjectMapManager.shared.lookup(subjectId: bgmId)
            await MainActor.run {
                self.mapEntry = entry
                if !backdrop.isEmpty {
                    backdropURL = URL(string: backdrop)
                }
            }
        } catch {
            print("Failed to load subject detail: \(error)")
        }

        isEpisodesLoading = true
        do {
            let response = try await bgmRepo.getEpisodes(id: bgmId)
            await MainActor.run {
                episodes = response.data
                isEpisodesLoading = false
            }
            Task {
                let stills = await TMDBEpisodeStillRepository.shared.getEpisodeStills(
                    subjectId: bgmId,
                    episodes: response.data,
                    database: database
                )
                self.episodeStills = stills
            }
        } catch {
            await MainActor.run {
                isEpisodesLoading = false
            }
            print("Failed to load episodes: \(error)")
        }

        // 异步并发拉取关联条目、演职员与吐槽箱
        Task {
            async let relatedTask = try? bgmRepo.getRelatedSubjects(subjectID: bgmId)
            async let charactersTask = try? bgmRepo.getSubjectCharacters(subjectID: bgmId)
            async let personsTask = try? bgmRepo.getSubjectPersons(subjectID: bgmId)
            async let commentsTask = try? bgmRepo.getSubjectComments(subjectID: bgmId, limit: 20, offset: 0)

            let (fetchedRelated, fetchedCharacters, fetchedPersons, fetchedComments) = await (
                relatedTask,
                charactersTask,
                personsTask,
                commentsTask
            )

            await MainActor.run {
                if let fetchedRelated {
                    self.relatedSubjects = AnimeDetailMetadataBuilder.prepareRelatedSubjects(fetchedRelated)
                }
                if let fetchedCharacters {
                    self.characters = fetchedCharacters
                }
                if let fetchedPersons {
                    self.persons = fetchedPersons
                }
                if let fetchedComments {
                    self.comments = fetchedComments.data.filter { !$0.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    self.commentsTotal = fetchedComments.total
                }
            }
        }

        if let profile = authenticatedProfile,
           profile.isAuthenticated,
           let bgmUserID = profile.effectiveBgmUserID {
            await refreshBangumiCollectionStates()

            do {
                let localStates = try await AniTVDatabase.localEpisodeWatchStates(
                    bgmUserID: bgmUserID,
                    episodeIDs: episodes.map(\.id),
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
        } else {
            await MainActor.run {
                subjectCollectionType = nil
                didLoadSubjectCollectionState = false
                userEpisodeCollectionTypesByEpisodeID = [:]
                localResumeSecondsByEpisodeID = [:]
            }
        }

        await MainActor.run {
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
        return watchedEpisodeIDs.contains(episode.id)
    }

    private var dedupedPersons: [BgmRelatedPersonDTO] {
        var seen = Set<String>()
        return persons.filter { seen.insert($0.uniqueKey).inserted }
    }

    private func loadMoreComments() async {
        guard !isLoadingMoreComments, comments.count < commentsTotal else { return }
        isLoadingMoreComments = true
        defer { isLoadingMoreComments = false }

        do {
            let response = try await BangumiRepository().getSubjectComments(
                subjectID: bgmId,
                limit: 20,
                offset: comments.count
            )
            let filtered = response.data.filter { !$0.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            await MainActor.run {
                var existing = Set(comments.map(\.id))
                for item in filtered where existing.insert(item.id).inserted {
                    comments.append(item)
                }
                commentsTotal = max(commentsTotal, response.total)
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
