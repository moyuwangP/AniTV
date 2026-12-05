//
//  SettingsView.swift
//  AniTV
//
//  Created by Codex on 2026/8/8.
//

import SwiftUI
import CoreImage.CIFilterBuiltins
import SQLiteData

enum SettingsSubpage: String, CaseIterable, Identifiable {
    case profile = "个人资料"
    case playerAndDanmaku = "播放器与弹幕"
    case dataSource = "数据源"
    case developerOptions = "开发者选项"
    case about = "关于"

    var id: String { rawValue }
}

struct SettingsView: View {
    private enum LocalSourceRoute: Equatable {
        case list
        case selectServerType
        case manageSource(Int)
        case configure(kind: LocalMediaSourceKind, editingSource: LocalMediaSourceConfig?)
    }

    @Binding var columnVisibility: NavigationSplitViewVisibility
    @Binding var isSidebarRevealLocked: Bool
    @EnvironmentObject private var bangumiOAuthManager: BangumiOAuthManager
    @Dependency(\.defaultDatabase) private var database
    @Namespace private var rightListFocusScope
    @FocusState private var focusedMainMenuSubpage: SettingsSubpage?
    @FocusState private var focusedSubpageItem: String?

    // Left panel illustration opacity constant (75%)
    private static let leftIllustrationOpacity: Double = 0.75
    private static let localSourceDisplayOrder: [LocalMediaSourceKind] = [.webdav, .jellyfin, .emby]

    init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = .constant(.detailOnly),
        isSidebarRevealLocked: Binding<Bool> = .constant(false)
    ) {
        self._columnVisibility = columnVisibility
        self._isSidebarRevealLocked = isSidebarRevealLocked
    }

    @State private var selectedSubpage: SettingsSubpage? = nil
    @State private var lastSelectedSubpage: SettingsSubpage? = nil
    @State private var showingLoginSheet: Bool = false
    @State private var showingLogoutConfirmation: Bool = false
    @State private var currentProfile: UserProfile? = nil
    @State private var isDebugRenderEnabled: Bool = TVOSMediaResolver.isDebugRenderEnabled

    // Setting values
    @State private var searchConcurrency: Int = 5
    @State private var completionThreshold: Double = 0.9
    @State private var isAutoPlayNext: Bool = true
    @State private var skipOPEDMode: SkipOPEDMode = AniTVDatabase.defaultSkipOPEDMode
    @State private var skipOPEDEndOffset: SkipOPEDEndOffset = AniTVDatabase.defaultSkipOPEDEndOffset
    @State private var isRememberDanmakuState: Bool = true
    @State private var danmakuDisplayArea: Double = AniTVDatabase.defaultDanmakuDisplayArea
    @State private var danmakuServerProvider: DanmakuServerProvider = AniTVDatabase.defaultDanmakuServerProvider
    @State private var danmuApiBaseURL: String = AniTVDatabase.defaultDanmuApiBaseURL
    @State private var danmuApiToken: String = AniTVDatabase.defaultDanmuApiToken
    @State private var isConfiguringDanmakuServer: Bool = false
    @State private var draftDanmuApiBaseURL: String = ""
    @State private var draftDanmuApiToken: String = ""
    @State private var danmuApiStatusMessage: String? = nil
    @State private var isTestingDanmuApi: Bool = false
    @State private var isHlsAdFilterEnabled: Bool = LocalHlsPlaybackPreparer.isEnabled
    @State private var subscriptionURLString: String = MediaSourceConfigLoader.defaultSubscriptionURL.absoluteString
    @State private var nsfwDisplayMode: NSFWDisplayMode = .off
    @State private var orderedMediaSourceNames: [String] = []
    @State private var editingOrderSourceName: String? = nil
    @State private var localSourceRoute: LocalSourceRoute? = nil
    @State private var localMediaSources: [LocalMediaSourceConfig] = []
    @State private var draftLocalSourceName: String = ""
    @State private var draftLocalSourceBaseURL: String = ""
    @State private var draftLocalSourceUsername: String = ""
    @State private var draftLocalSourcePassword: String = ""
    @State private var draftLocalSourceApiKey: String = ""
    @State private var draftLocalSourceStatusMessage: String? = nil
    @State private var isTestingLocalSource: Bool = false
    @State private var localSourceStatusMessage: String? = nil
    @State private var sourcePendingDeletion: LocalMediaSourceConfig? = nil
    @State private var isRefreshingSubscription: Bool = false
    private enum SourceOrderMenuAction: Hashable {
        case moveToTop
        case editOrder
        case cancel
    }

    @State private var subscriptionRefreshStatus: String? = nil
    @State private var sourceOrderMenuTarget: String? = nil
    @State private var isSourceOrderMenuInteractive: Bool = false
    @FocusState private var focusedOrderMenuAction: SourceOrderMenuAction?
    @Namespace private var sourceOrderMenuFocusScope
    @State private var sourceOrderScrollTarget: String? = nil
    @State private var sourceOrderScrollToken: Int = 0
    @State private var activeDropdown: SettingsDropdownPresentation? = nil
    @State private var dropdownReturnFocusID: String? = nil
    @FocusState private var focusedDropdownOptionIndex: Int?
    @Namespace private var dropdownFocusScope

    private enum BangumiOAuthConfig {
        static let clientID = AppConfig.bangumiOAuthClientID
        static let appCallbackURL = BangumiOAuthManager.defaultRedirectURI
        static let secret = AppConfig.bangumiOAuthClientSecret
    }

    private var currentTitle: String {
        if isConfiguringDanmakuServer {
            return "弹幕服务"
        }
        switch localSourceRoute {
        case .list:
            return "本地媒体源"
        case .selectServerType:
            return "添加本地媒体源"
        case .manageSource(let sourceID):
            return localMediaSources.first(where: { $0.id == sourceID })?.name ?? "本地媒体源"
        case .configure(let kind, let editingSource):
            return editingSource == nil ? "添加 \(kind.displayName)" : "修改 \(kind.displayName)"
        case nil:
            return selectedSubpage?.rawValue ?? "设置"
        }
    }

    private func defaultFocusItem(for subpage: SettingsSubpage) -> String {
        switch subpage {
        case .profile:
            return currentProfile?.isAuthenticated == true ? "profile_logout" : "profile_login"
        case .playerAndDanmaku:
            return "player_threshold"
        case .dataSource:
            return "datasource_local_sources"
        case .developerOptions:
            return "developer_debug"
        case .about:
            return "about_repo"
        }
    }

    private var isSettingsOverlayPresented: Bool {
        sourceOrderMenuTarget != nil || activeDropdown != nil
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Header Title
                headerView

                HStack(alignment: .top, spacing: 60) {
                    // Left Panel
                    leftPanelView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // Right Panel
                    rightPanelView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 60)
                .padding(.top, 20)
                .padding(.bottom, 60)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .environment(\.presentSettingsDropdown) { presentation in
                openDropdown(presentation)
            }
            .disabled(isSourceOrderMenuInteractive || activeDropdown != nil)

            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .overlay(Color.black.opacity(0.35))
                .ignoresSafeArea()
                .opacity(isSettingsOverlayPresented ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .animation(.easeOut(duration: 0.18), value: isSettingsOverlayPresented)
                .zIndex(90)

            if let targetSourceName = sourceOrderMenuTarget {
                sourceOrderActionOverlay(for: targetSourceName)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(100)
            }

            if let dropdown = activeDropdown {
                dropdownPickerOverlay(for: dropdown)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(110)
            }
        }
        .toolbar(editingOrderSourceName != nil ? .hidden : .automatic, for: .navigationBar)
        .task {
            await loadSettings()
        }
        .onDisappear {
            isSidebarRevealLocked = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .userProfileDidChange)) { _ in
            Task {
                await loadSettings()
                if currentProfile?.isAuthenticated == true, showingLoginSheet {
                    showingLoginSheet = false
                }
                if selectedSubpage == .profile {
                    focusedSubpageItem = defaultFocusItem(for: .profile)
                }
            }
        }
        .onExitCommand {
            if activeDropdown != nil {
                dismissActiveDropdown()
            } else if let target = sourceOrderMenuTarget {
                dismissSourceOrderMenu(refocusing: target)
            } else if editingOrderSourceName != nil {
                commitMediaSourceOrderEditing()
            } else if isConfiguringDanmakuServer {
                withAnimation(.easeInOut(duration: 0.25)) {
                    isConfiguringDanmakuServer = false
                }
                restoreSubpageFocus("danmaku_api_config")
            } else if let route = localSourceRoute {
                switch route {
                case .configure(let kind, let editingSource):
                    draftLocalSourceStatusMessage = nil
                    if let editingSource {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            localSourceRoute = .manageSource(editingSource.id)
                        }
                        restoreSubpageFocus("local_source_action_edit")
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            localSourceRoute = .selectServerType
                        }
                        restoreSubpageFocus("local_source_type_\(kind.rawValue)")
                    }
                case .manageSource(let sourceID):
                    localSourceStatusMessage = nil
                    withAnimation(.easeInOut(duration: 0.25)) {
                        localSourceRoute = .list
                    }
                    restoreSubpageFocus("local_source_\(sourceID)")
                case .selectServerType:
                    withAnimation(.easeInOut(duration: 0.25)) {
                        localSourceRoute = .list
                    }
                    restoreSubpageFocus("local_source_add")
                case .list:
                    localSourceStatusMessage = nil
                    withAnimation(.easeInOut(duration: 0.25)) {
                        localSourceRoute = nil
                    }
                    restoreSubpageFocus("datasource_local_sources")
                }
            } else if selectedSubpage != nil {
                let target = lastSelectedSubpage ?? .profile
                focusedSubpageItem = nil
                withAnimation(.easeInOut(duration: 0.28)) {
                    selectedSubpage = nil
                }
                restoreMainMenuFocus(target)
            } else {
                withAnimation(.easeInOut(duration: 0.28)) {
                    columnVisibility = .all
                }
            }
        }
        .onChange(of: editingOrderSourceName) { _, newSourceName in
            let shouldLock = (newSourceName != nil || isSourceOrderMenuInteractive || activeDropdown != nil)
            isSidebarRevealLocked = shouldLock
            if shouldLock {
                columnVisibility = .detailOnly
            }
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            if let editingOrderSourceName, newVisibility != .detailOnly {
                columnVisibility = .detailOnly
                focusedSubpageItem = sourceOrderFocusID(for: editingOrderSourceName)
            }
        }
        .onChange(of: selectedSubpage) { _, newSubpage in
            editingOrderSourceName = nil
            sourceOrderMenuTarget = nil
            isSourceOrderMenuInteractive = false
            focusedOrderMenuAction = nil
            activeDropdown = nil
            dropdownReturnFocusID = nil
            focusedDropdownOptionIndex = nil
            isSidebarRevealLocked = false
            isConfiguringDanmakuServer = false
            localSourceRoute = nil
            localSourceStatusMessage = nil
            draftLocalSourceStatusMessage = nil
            if let newSubpage {
                focusedMainMenuSubpage = nil
                restoreSubpageFocus(defaultFocusItem(for: newSubpage))
            }
        }
        .alert(
            "删除本地媒体源",
            isPresented: Binding(
                get: { sourcePendingDeletion != nil },
                set: { if !$0 { sourcePendingDeletion = nil } }
            )
        ) {
            if let source = sourcePendingDeletion {
                Button("删除", role: .destructive) {
                    Task {
                        try? await AniTVDatabase.deleteLocalMediaSource(id: source.id, in: database)
                        await loadSettings()
                        sourcePendingDeletion = nil
                        localSourceStatusMessage = "已删除「\(source.name)」"
                        withAnimation(.easeInOut(duration: 0.25)) {
                            localSourceRoute = .list
                        }
                        restoreSubpageFocus("local_source_add")
                    }
                }
                Button("取消", role: .cancel) {
                    sourcePendingDeletion = nil
                }
            }
        } message: {
            if let source = sourcePendingDeletion {
                Text("确定要删除「\(source.name)」（\(source.kind.displayName)）吗？")
            }
        }
        .fullScreenCover(isPresented: $showingLoginSheet) {
            OOBEProfileSetupView(
                isAuthenticating: bangumiOAuthManager.isAuthenticating,
                statusMessage: bangumiOAuthManager.statusMessage,
                lanEntryURL: bangumiOAuthManager.lanEntryURL,
                lanServiceStatus: bangumiOAuthManager.lanServiceStatus,
                createGuestAction: {
                    Task {
                        if currentProfile == nil {
                            _ = try? await AniTVDatabase.insertGuestUserProfile(in: database)
                        }
                        await loadSettings()
                        showingLoginSheet = false
                    }
                },
                connectBangumiAction: {
                    bangumiOAuthManager.startLogin(
                        clientID: BangumiOAuthConfig.clientID,
                        clientSecret: BangumiOAuthConfig.secret,
                        redirectURI: BangumiOAuthConfig.appCallbackURL
                    )
                },
                onAppearAction: {
                    bangumiOAuthManager.ensureLANServerRunning()
                },
                onDismiss: {
                    showingLoginSheet = false
                }
            )
        }
        .onChange(of: showingLoginSheet) { _, isShowing in
            if !isShowing {
                Task {
                    await loadSettings()
                    if selectedSubpage == .profile {
                        focusedSubpageItem = defaultFocusItem(for: .profile)
                    }
                }
            }
        }
        .onChange(of: bangumiOAuthManager.authenticatedSession) { _, session in
            if session != nil {
                Task {
                    await loadSettings()
                    if currentProfile?.isAuthenticated == true {
                        showingLoginSheet = false
                    }
                }
            }
        }
        .alert("退出登录", isPresented: $showingLogoutConfirmation) {
            Button("退出登录", role: .destructive) {
                Task {
                    try? await AniTVDatabase.logoutCurrentUser(in: database)
                    await loadSettings()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("确定要退出当前账号吗？")
        }
    }

    // MARK: - Header
    private var headerView: some View {
        HStack {
            Spacer()
            Text(currentTitle)
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
        }
        .padding(.horizontal, 60)
        .padding(.top, 60)
        .padding(.bottom, 30)
    }

    // MARK: - Left Panel Views (Consistent illustration size & position with crossfade)
    @ViewBuilder
    private var leftPanelView: some View {
        VStack(spacing: 24) {
            // Fixed-size illustration container
            ZStack {
                currentLeftIllustration
                    .opacity(Self.leftIllustrationOpacity)
                    .id(selectedSubpage?.rawValue ?? "home_illustration")
                    .transition(.opacity)
            }
            .frame(width: 540, height: 380)

            // Fixed-size hint container so the icon above never jumps
            ZStack(alignment: .top) {
                if let hint = currentLeftHint {
                    Text(hint)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 480)
                        .id(hint)
                        .transition(.opacity)
                }
            }
            .frame(width: 540, height: 80, alignment: .top)
            .animation(.easeInOut(duration: 0.2), value: currentLeftHint)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    @ViewBuilder
    private var currentLeftIllustration: some View {
        if let subpage = selectedSubpage {
            switch subpage {
            case .profile:
                profileLeftIllustration
            case .playerAndDanmaku:
                playerAndDanmakuLeftIllustration
            case .dataSource:
                dataSourceLeftIllustration
            case .developerOptions:
                developerOptionsLeftIllustration
            case .about:
                aboutLeftIllustration
            }
        } else {
            homeLeftIllustration
        }
    }

    private var currentLeftHint: String? {
        if let editingOrderSourceName {
            return "按遥控器上下键调整「\(editingOrderSourceName)」的顺序，按确认键或返回键保存"
        }
        if isConfiguringDanmakuServer {
            return danmuApiStatusMessage
        }
        if let route = localSourceRoute {
            switch route {
            case .list:
                return localSourceStatusMessage
            case .selectServerType:
                return nil
            case .manageSource(let sourceID):
                if let localSourceStatusMessage {
                    return localSourceStatusMessage
                }
                if let source = localMediaSources.first(where: { $0.id == sourceID }) {
                    return "\(source.kind.displayName) · \(source.baseURL)"
                }
                return nil
            case .configure:
                return draftLocalSourceStatusMessage
            }
        }
        if let item = focusedSubpageItem {
            switch item {
            case "developer_debug":
                return "前台渲染解析 m3u8 时的WKWebView"
            case "player_ad_filter":
                return "自动识别并跳过 m3u8 视频源中插入的切片广告"
            case "player_skip_oped_end_offset":
                return "设置跳过 OP/ED 时目标的落点"
            case "datasource_subscription":
                return subscriptionRefreshStatus
            default:
                return nil
            }
        }
        if selectedSubpage == .developerOptions {
            return "前台渲染解析 m3u8 时的WKWebView"
        }
        return nil
    }

    // Home Left Illustration (Gear)
    private var homeLeftIllustration: some View {
        Image(systemName: "gear")
            .resizable()
            .scaledToFit()
            .frame(width: 360, height: 360)
            .foregroundStyle(.white)
    }

    // Profile Left Illustration (Person)
    private var profileLeftIllustration: some View {
        Image(systemName: "person")
            .resizable()
            .scaledToFit()
            .frame(width: 360, height: 360)
            .foregroundStyle(.white)
    }

    // Subpage Left Illustrations
    private var playerAndDanmakuLeftIllustration: some View {
        VStack(spacing: 20) {
            ZStack {
                RoundedRectangle(cornerRadius: 48, style: .continuous)
                    .stroke(.white, lineWidth: 20)
                    .frame(width: 460, height: 300)

                Image(systemName: "play.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 120, height: 120)
                    .foregroundStyle(.white)
                    .offset(x: 8)
            }

            Capsule()
                .fill(.white)
                .frame(width: 220, height: 24)
        }
        .frame(width: 540, height: 380)
    }

    private var dataSourceLeftIllustration: some View {
        HStack(spacing: 32) {
            VStack(spacing: 24) {
                Capsule()
                    .fill(.white)
                    .frame(width: 200, height: 32)
                Capsule()
                    .fill(.white)
                    .frame(width: 150, height: 32)
                Capsule()
                    .fill(.white)
                    .frame(width: 150, height: 32)
                Capsule()
                    .fill(.white)
                    .frame(width: 150, height: 32)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 28)
                    .stroke(.white, lineWidth: 18)
                    .frame(width: 240, height: 260)

                VStack(spacing: 20) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(.white.opacity(0.8))
                        .frame(width: 140, height: 80)

                    RoundedRectangle(cornerRadius: 10)
                        .fill(.white.opacity(0.8))
                        .frame(width: 140, height: 80)
                }

                // Sprocket holes along left and right
                VStack(spacing: 12) {
                    ForEach(0..<4) { _ in
                        HStack(spacing: 196) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(.white)
                                .frame(width: 20, height: 20)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(.white)
                                .frame(width: 20, height: 20)
                        }
                    }
                }
            }
        }
        .frame(width: 540, height: 380)
    }

    private var developerOptionsLeftIllustration: some View {
        Text("{ }")
            .font(.system(size: 320, weight: .light, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 360, height: 360)
    }

    private var aboutLeftIllustration: some View {
        Image(systemName: "info.circle")
            .resizable()
            .scaledToFit()
            .frame(width: 360, height: 360)
            .foregroundStyle(.white)
    }

    // MARK: - Right Panel Views (FocusGuide enabled)
    @ViewBuilder
    private var rightPanelView: some View {
        ZStack(alignment: .topLeading) {
            mainSettingsNavigationMenu
                .offset(x: selectedSubpage == nil ? 0 : -100)
                .opacity(selectedSubpage == nil ? 1 : 0)
                .allowsHitTesting(selectedSubpage == nil)
                .disabled(selectedSubpage != nil)

            if let subpage = selectedSubpage {
                subpageView(for: subpage)
                    .defaultFocus($focusedSubpageItem, defaultFocusItem(for: subpage), priority: .userInitiated)
                    .transition(
                        .asymmetric(
                            insertion: .offset(x: 100).combined(with: .opacity),
                            removal: .offset(x: 100).combined(with: .opacity)
                        )
                    )
                    .id("subpage_\(subpage.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusScope(rightListFocusScope)
        .focusSection()
    }

    @ViewBuilder
    private func subpageView(for subpage: SettingsSubpage) -> some View {
        switch subpage {
        case .profile:
            profileSettingsOptions
        case .playerAndDanmaku:
            playerAndDanmakuSettingsOptions
        case .dataSource:
            dataSourceSettingsOptions
        case .developerOptions:
            developerOptionsSettingsOptions
        case .about:
            aboutSettingsOptions
        }
    }

    // Main Navigation Menu (5 categories)
    private var mainSettingsNavigationMenu: some View {
        VStack(spacing: 16) {
            ForEach(SettingsSubpage.allCases) { subpage in
                Button {
                    lastSelectedSubpage = subpage
                    focusedMainMenuSubpage = nil
                    withAnimation(.easeInOut(duration: 0.28)) {
                        selectedSubpage = subpage
                    }
                    restoreSubpageFocus(defaultFocusItem(for: subpage))
                } label: {
                    SettingsRowContent {
                        HStack {
                            Text(subpage.rawValue)
                                .font(.headline.weight(.medium))

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                }
                .buttonStyle(CleanButtonStyle())
                .accessibilityIdentifier("settings_subpage_\(subpage.rawValue)")
                .focused($focusedMainMenuSubpage, equals: subpage)
            }
        }
        .defaultFocus($focusedMainMenuSubpage, lastSelectedSubpage ?? .profile, priority: selectedSubpage == nil ? .userInitiated : .automatic)
    }

    // Subpage: Profile
    @ViewBuilder
    private var profileSettingsOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let profile = currentProfile, profile.isAuthenticated {
                Text("账号信息")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))

                if let nickname = profile.nickname, !nickname.isEmpty {
                    SettingsRowButton {
                    } label: {
                        HStack {
                            Text("用户名")
                                .font(.headline.weight(.medium))

                            Spacer()

                            Text(nickname)
                                .font(.headline.weight(.semibold))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .focused($focusedSubpageItem, equals: "profile_username")
                }

                SettingsRowButton {
                    showingLogoutConfirmation = true
                } label: {
                    HStack {
                        Text("退出登录")
                            .font(.headline.weight(.medium))

                        Spacer()
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .focused($focusedSubpageItem, equals: "profile_logout")

                Text("内容偏好")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 10)

                SettingsDropdownRow(
                    title: "NSFW 内容",
                    selection: Binding(
                        get: { nsfwDisplayMode },
                        set: { newMode in
                            guard newMode != nsfwDisplayMode else { return }
                            nsfwDisplayMode = newMode
                            Task {
                                try? await AniTVDatabase.setNSFWDisplayMode(newMode, in: database)
                            }
                        }
                    ),
                    options: NSFWDisplayMode.allCases.map {
                        SettingsDropdownOption(title: $0.displayTitle, value: $0)
                    },
                    accessibilityIdentifier: "settings_nsfw_dropdown"
                )
                .focused($focusedSubpageItem, equals: "profile_nsfw_mode")
            } else {
                Text("账号状态")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))

                SettingsRowButton {
                    showingLoginSheet = true
                } label: {
                    HStack {
                        Text("登录")
                            .font(.headline.weight(.medium))

                        Spacer()
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .focused($focusedSubpageItem, equals: "profile_login")
            }
        }
    }

    // Subpage: Player & Danmaku
    @ViewBuilder
    private var playerAndDanmakuSettingsOptions: some View {
        if isConfiguringDanmakuServer {
            danmakuServerSettingsOptions
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                Text("播放器")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))

                SettingsDropdownRow(
                    title: "自动标记为看过",
                    selection: Binding(
                        get: { SettingsValueNormalizer.normalizedCompletionThreshold(completionThreshold) },
                        set: { newValue in
                            guard abs(newValue - completionThreshold) >= 0.001 else { return }
                            completionThreshold = newValue
                            Task {
                                try? await AniTVDatabase.setPlaybackCompletionThreshold(newValue, in: database)
                            }
                        }
                    ),
                    options: SettingsValueNormalizer.completionThresholdOptions.map {
                        SettingsDropdownOption(title: "\(Int($0 * 100))%", value: $0)
                    },
                    accessibilityIdentifier: "settings_completion_threshold_dropdown"
                )
                .focused($focusedSubpageItem, equals: "player_threshold")

                SettingsRowButton {
                    isAutoPlayNext.toggle()
                    Task {
                        try? await AniTVDatabase.setAutoPlayNextEnabled(isAutoPlayNext, in: database)
                    }
                } label: {
                    HStack {
                        Text("自动连播")
                            .font(.headline.weight(.medium))

                        Spacer()

                        Text(isAutoPlayNext ? "是" : "否")
                            .font(.headline.weight(.semibold))
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .focused($focusedSubpageItem, equals: "player_autoplay")

                SettingsRowButton {
                    isHlsAdFilterEnabled.toggle()
                    LocalHlsPlaybackPreparer.isEnabled = isHlsAdFilterEnabled
                } label: {
                    HStack {
                        Text("过滤切片广告 (实验性)")
                            .font(.headline.weight(.medium))

                        Spacer()

                        Text(isHlsAdFilterEnabled ? "是" : "否")
                            .font(.headline.weight(.semibold))
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .focused($focusedSubpageItem, equals: "player_ad_filter")

                SettingsDropdownRow(
                    title: "跳过片头片尾",
                    selection: Binding(
                        get: { skipOPEDMode },
                        set: { newValue in
                            guard newValue != skipOPEDMode else { return }
                            skipOPEDMode = newValue
                            Task {
                                try? await AniTVDatabase.setSkipOPEDMode(newValue, in: database)
                            }
                        }
                    ),
                    options: SkipOPEDMode.allCases.map {
                        SettingsDropdownOption(title: $0.displayTitle, value: $0)
                    },
                    accessibilityIdentifier: "settings_skip_oped_dropdown"
                )
                .focused($focusedSubpageItem, equals: "player_skip_oped")

                SettingsDropdownRow(
                    title: "跳过落点",
                    selection: Binding(
                        get: { skipOPEDEndOffset },
                        set: { newValue in
                            guard newValue != skipOPEDEndOffset else { return }
                            skipOPEDEndOffset = newValue
                            Task {
                                try? await AniTVDatabase.setSkipOPEDEndOffset(newValue, in: database)
                            }
                        }
                    ),
                    options: SkipOPEDEndOffset.allCases.map {
                        SettingsDropdownOption(title: $0.displayTitle, value: $0)
                    },
                    accessibilityIdentifier: "settings_skip_oped_offset_dropdown"
                )
                .focused($focusedSubpageItem, equals: "player_skip_oped_end_offset")

                Text("弹幕")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 10)

                SettingsRowButton {
                    isRememberDanmakuState.toggle()
                    Task {
                        try? await AniTVDatabase.setRememberDanmakuStateEnabled(isRememberDanmakuState, in: database)
                    }
                } label: {
                    HStack {
                        Text("记住弹幕开关状态")
                            .font(.headline.weight(.medium))

                        Spacer()

                        Text(isRememberDanmakuState ? "是" : "否")
                            .font(.headline.weight(.semibold))
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .focused($focusedSubpageItem, equals: "danmaku_remember_state")

                SettingsDropdownRow(
                    title: "默认弹幕区域",
                    selection: Binding(
                        get: { SettingsValueNormalizer.normalizedDanmakuDisplayArea(danmakuDisplayArea) },
                        set: { newValue in
                            guard abs(newValue - danmakuDisplayArea) >= 0.001 else { return }
                            danmakuDisplayArea = newValue
                            Task {
                                try? await AniTVDatabase.setDanmakuDisplayArea(newValue, in: database)
                            }
                        }
                    ),
                    options: SettingsValueNormalizer.danmakuAreaOptions.map {
                        SettingsDropdownOption(title: $0.title, value: $0.value)
                    },
                    accessibilityIdentifier: "settings_danmaku_area_dropdown"
                )
                .focused($focusedSubpageItem, equals: "danmaku_display_area")

                SettingsRowButton {
                    draftDanmuApiBaseURL = danmuApiBaseURL
                    draftDanmuApiToken = danmuApiToken
                    danmuApiStatusMessage = nil
                    withAnimation(.easeInOut(duration: 0.25)) {
                        isConfiguringDanmakuServer = true
                    }
                    restoreSubpageFocus("danmaku_server_provider")
                } label: {
                    HStack {
                        Text("弹幕服务")
                            .font(.headline.weight(.medium))

                        Spacer()

                        HStack(spacing: 10) {
                            Text(danmuApiSummaryLabel)
                                .font(.headline.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .accessibilityIdentifier("danmaku_api_config_button")
                .focused($focusedSubpageItem, equals: "danmaku_api_config")
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
            }
            .scrollClipDisabled()
        }
    }

    private var danmakuServerSettingsOptions: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                SettingsDropdownRow(
                    title: "弹幕源",
                    selection: Binding(
                        get: { danmakuServerProvider },
                        set: { newProvider in
                            guard newProvider != danmakuServerProvider else { return }
                            danmakuServerProvider = newProvider
                            if newProvider == .dandanplay {
                                Task {
                                    try? await AniTVDatabase.setDanmakuServerProvider(.dandanplay, in: database)
                                    DanDanPlayCacheManager.shared.clearAllCache()
                                    danmuApiStatusMessage = nil
                                }
                            } else {
                                danmuApiStatusMessage = nil
                            }
                        }
                    ),
                    options: DanmakuServerProvider.allCases.map {
                        SettingsDropdownOption(title: $0.displayTitle, value: $0)
                    },
                    accessibilityIdentifier: "danmaku_server_provider_dropdown"
                )
                .focused($focusedSubpageItem, equals: "danmaku_server_provider")

                if danmakuServerProvider == .custom {
                    SettingsFormInputRow(
                        title: "服务器地址",
                        placeholder: "例如：https://danmu.example.com",
                        text: $draftDanmuApiBaseURL,
                        focusID: "danmaku_server_url",
                        focusedItem: $focusedSubpageItem,
                        keyboardType: .URL,
                        accessibilityIdentifier: "danmaku_server_url_input"
                    )

                    SettingsFormInputRow(
                        title: "Access Token",
                        placeholder: "可选（若地址已包含 Token 请留空）",
                        text: $draftDanmuApiToken,
                        focusID: "danmaku_server_token",
                        focusedItem: $focusedSubpageItem,
                        accessibilityIdentifier: "danmaku_server_token_input"
                    )

                    SettingsRowButton {
                        testCustomDanmakuServerConnection()
                    } label: {
                        HStack {
                            Text("测试连接")
                                .font(.headline.weight(.medium))

                            Spacer()

                            if isTestingDanmuApi {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "network")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .disabled(
                        draftDanmuApiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isTestingDanmuApi
                    )
                    .focused($focusedSubpageItem, equals: "danmaku_server_test")
                    .padding(.top, 6)

                    SettingsRowButton {
                        saveCustomDanmakuServerConfig()
                    } label: {
                        HStack {
                            Text("保存")
                                .font(.headline.weight(.medium))

                            Spacer()

                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 18, weight: .semibold))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .disabled(draftDanmuApiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .focused($focusedSubpageItem, equals: "danmaku_server_save")
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
        }
        .scrollClipDisabled()
        .defaultFocus($focusedSubpageItem, "danmaku_server_provider", priority: .userInitiated)
    }

    // Subpage: Data Source
    @ViewBuilder
    private var dataSourceSettingsOptions: some View {
        switch localSourceRoute {
        case .list:
            localMediaSourcesOptions
        case .selectServerType:
            localMediaSourceTypeSelectionOptions
        case .manageSource(let sourceID):
            localMediaSourceManageOptions(sourceID: sourceID)
        case .configure(let kind, let editingSource):
            localMediaSourceFormOptions(kind: kind, editingSource: editingSource)
        case nil:
            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        SettingsRowButton {
                            localSourceStatusMessage = nil
                            withAnimation(.easeInOut(duration: 0.25)) {
                                localSourceRoute = .list
                            }
                            restoreSubpageFocus("local_source_add")
                        } label: {
                            HStack {
                                Text("本地媒体源")
                                    .font(.headline.weight(.medium))

                                Spacer()

                                HStack(spacing: 10) {
                                    let enabledCount = localMediaSources.filter(\.isEnabled).count
                                    Text(enabledCount > 0 ? "\(enabledCount) 个已启用" : "未配置")
                                        .font(.headline.weight(.semibold))

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                            }
                            .padding(.horizontal, 28)
                            .frame(height: 76)
                        }
                        .accessibilityIdentifier("datasource_local_sources_button")
                        .focused($focusedSubpageItem, equals: "datasource_local_sources")
                        .disabled(editingOrderSourceName != nil)

                        SettingsDropdownRow(
                            title: "播放查询并发数",
                            selection: Binding(
                                get: { SettingsValueNormalizer.normalizedSearchConcurrency(searchConcurrency) },
                                set: { newValue in
                                    guard newValue != searchConcurrency else { return }
                                    searchConcurrency = newValue
                                    Task {
                                        try? await AniTVDatabase.setPlaybackSearchConcurrency(newValue, in: database)
                                    }
                                }
                            ),
                            options: SettingsValueNormalizer.searchConcurrencyOptions.map {
                                SettingsDropdownOption(title: "\($0)", value: $0)
                            },
                            accessibilityIdentifier: "settings_search_concurrency_dropdown"
                        )
                        .focused($focusedSubpageItem, equals: "datasource_concurrency")
                        .disabled(editingOrderSourceName != nil)

                        Text("订阅")
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.top, 10)

                        SettingsRowButton {
                            refreshSubscriptionNow()
                        } label: {
                            HStack(spacing: 12) {
                                Text(subscriptionURLString)
                                    .font(.callout)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Spacer()

                                if isRefreshingSubscription {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text("刷新")
                                        .font(.callout.weight(.semibold))
                                }
                            }
                            .padding(.horizontal, 28)
                            .frame(height: 76)
                        }
                        .focused($focusedSubpageItem, equals: "datasource_subscription")
                        .disabled(editingOrderSourceName != nil)

                        HStack {
                            Text("视频源顺序")
                                .font(.body)
                                .foregroundStyle(.white.opacity(0.6))

                            Spacer()

                            Text(editingOrderSourceName != nil ? "上下键调整 · 确认或返回保存" : "长按调整顺序")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(editingOrderSourceName != nil ? 0.85 : 0.48))
                        }
                        .padding(.top, 10)

                        if orderedMediaSourceNames.isEmpty {
                            Text("暂无可用视频源")
                                .font(.callout)
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(Array(orderedMediaSourceNames.enumerated()), id: \.element) { index, sourceName in
                                let focusID = sourceOrderFocusID(for: sourceName)
                                let isEditingThisRow = editingOrderSourceName == sourceName
                                let isAnyRowEditing = editingOrderSourceName != nil

                                TVSourceOrderRow(
                                    index: index,
                                    sourceName: sourceName,
                                    isEditing: isEditingThisRow,
                                    isDimmed: isAnyRowEditing && !isEditingThisRow,
                                    isDisabled: isAnyRowEditing && !isEditingThisRow,
                                    onSelect: {
                                        if isAnyRowEditing {
                                            commitMediaSourceOrderEditing()
                                        }
                                    },
                                    onLongPressBegan: {
                                        if !isAnyRowEditing {
                                            openSourceOrderMenuVisual(for: sourceName)
                                        }
                                    },
                                    onLongPressEnded: {
                                        activateSourceOrderMenuFocus(for: sourceName)
                                    },
                                    onMoveDirection: { direction in
                                        switch direction {
                                        case .up:
                                            moveEditingMediaSource(sourceName, delta: -1, scrollProxy: scrollProxy)
                                        case .down:
                                            moveEditingMediaSource(sourceName, delta: 1, scrollProxy: scrollProxy)
                                        case .left, .right:
                                            focusedSubpageItem = focusID
                                        @unknown default:
                                            focusedSubpageItem = focusID
                                        }
                                    },
                                    onFocusChange: { nowFocused in
                                        if nowFocused, focusedSubpageItem != focusID {
                                            focusedSubpageItem = focusID
                                        }
                                    }
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: 72)
                                .focused($focusedSubpageItem, equals: focusID)
                                .id(focusID)
                            }
                        }
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 24)
                }
                .scrollClipDisabled()
                .defaultFocus($focusedSubpageItem, "datasource_local_sources", priority: .userInitiated)
                .onChange(of: sourceOrderScrollToken) { _, _ in
                    guard let targetID = sourceOrderScrollTarget else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        scrollProxy.scrollTo(targetID, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func sourceOrderActionOverlay(for sourceName: String) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 10) {
                Text(sourceName)
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text("调整视频源顺序")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.bottom, 18)

            sourceOrderOverlayButton(
                title: "移到第一位",
                action: .moveToTop,
                accessibilityID: "source_order_menu_move_top"
            ) {
                moveMediaSourceToTop(sourceName)
            }

            sourceOrderOverlayButton(
                title: "编辑顺序",
                action: .editOrder,
                accessibilityID: "source_order_menu_edit_order"
            ) {
                beginEditingMediaSourceOrder(sourceName)
            }

            sourceOrderOverlayButton(
                title: "取消",
                action: .cancel,
                accessibilityID: "source_order_menu_cancel"
            ) {
                dismissSourceOrderMenu(refocusing: sourceName)
            }
            .padding(.top, 10)
        }
        .frame(width: 440)
        .defaultFocus($focusedOrderMenuAction, .moveToTop, priority: .userInitiated)
        .focusScope(sourceOrderMenuFocusScope)
        .focusSection()
    }

    private func sourceOrderOverlayButton(
        title: String,
        action: SourceOrderMenuAction,
        accessibilityID: String,
        handler: @escaping () -> Void
    ) -> some View {
        let isVisuallyFocused =
            (focusedOrderMenuAction == action) ||
            (!isSourceOrderMenuInteractive && action == .moveToTop)

        return Button(action: handler) {
            Text(title)
                .font(.system(size: 28, weight: isVisuallyFocused ? .semibold : .medium))
                .frame(maxWidth: .infinity)
                .frame(height: 66)
                .foregroundStyle(isVisuallyFocused ? Color.black : Color.white)
                .background(
                    Capsule()
                        .fill(isVisuallyFocused ? Color.white : Color.white.opacity(0.15))
                )
                .scaleEffect(isVisuallyFocused ? 1.05 : 1.0)
                .shadow(
                    color: isVisuallyFocused ? Color.black.opacity(0.38) : .clear,
                    radius: isVisuallyFocused ? 16 : 0,
                    y: isVisuallyFocused ? 8 : 0
                )
                .animation(.easeInOut(duration: 0.14), value: isVisuallyFocused)
        }
        .buttonStyle(SettingsRowButtonStyle(enablePressScale: true))
        .accessibilityIdentifier(accessibilityID)
        .focused($focusedOrderMenuAction, equals: action)
        .disabled(!isSourceOrderMenuInteractive)
    }

    @ViewBuilder
    private func dropdownPickerOverlay(for presentation: SettingsDropdownPresentation) -> some View {
        VStack(spacing: 14) {
            Text(presentation.title)
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.bottom, 18)

            ForEach(Array(presentation.optionTitles.enumerated()), id: \.offset) { index, optionTitle in
                let isSelected = index == presentation.selectedIndex
                let isVisuallyFocused =
                    (focusedDropdownOptionIndex == index) ||
                    (focusedDropdownOptionIndex == nil && isSelected)

                Button {
                    presentation.onSelectIndex(index)
                    dismissActiveDropdown()
                } label: {
                    ZStack {
                        Text(optionTitle)
                            .font(.system(size: 28, weight: isVisuallyFocused ? .semibold : .medium))
                            .lineLimit(1)

                        HStack {
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 22, weight: .bold))
                            }
                        }
                        .padding(.horizontal, 26)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .foregroundStyle(isVisuallyFocused ? Color.black : Color.white)
                    .background(
                        Capsule()
                            .fill(isVisuallyFocused ? Color.white : Color.white.opacity(0.15))
                    )
                    .scaleEffect(isVisuallyFocused ? 1.05 : 1.0)
                    .shadow(
                        color: isVisuallyFocused ? Color.black.opacity(0.38) : .clear,
                        radius: isVisuallyFocused ? 16 : 0,
                        y: isVisuallyFocused ? 8 : 0
                    )
                    .animation(.easeInOut(duration: 0.14), value: isVisuallyFocused)
                }
                .buttonStyle(SettingsRowButtonStyle(enablePressScale: true))
                .accessibilityLabel(optionTitle)
                .accessibilityIdentifier("settings_dropdown_option_\(index)")
                .focused($focusedDropdownOptionIndex, equals: index)
            }
        }
        .frame(width: 460)
        .defaultFocus($focusedDropdownOptionIndex, presentation.selectedIndex, priority: .userInitiated)
        .focusScope(dropdownFocusScope)
        .focusSection()
    }

    private var localMediaSourcesOptions: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                SettingsRowButton {
                    localSourceStatusMessage = nil
                    withAnimation(.easeInOut(duration: 0.25)) {
                        localSourceRoute = .selectServerType
                    }
                    restoreSubpageFocus("local_source_type_webdav")
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.headline)
                        Text("添加本地媒体源")
                            .font(.headline.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 74)
                }
                .accessibilityIdentifier("local_source_add_button")
                .focused($focusedSubpageItem, equals: "local_source_add")

                ForEach(localMediaSources) { source in
                    SettingsRowButton {
                        localSourceStatusMessage = nil
                        withAnimation(.easeInOut(duration: 0.25)) {
                            localSourceRoute = .manageSource(source.id)
                        }
                        restoreSubpageFocus("local_source_action_edit")
                    } label: {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 10) {
                                    Text(source.name)
                                        .font(.headline.weight(.semibold))
                                        .lineLimit(1)
                                    Text(source.kind.displayName)
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.gray.opacity(0.3)))
                                }
                                Text(source.baseURL)
                                    .font(.caption)
                                    .opacity(0.7)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            HStack(spacing: 10) {
                                Text(source.isEnabled ? "已启用" : "已停用")
                                    .font(.callout.weight(.semibold))
                                    .opacity(source.isEnabled ? 1.0 : 0.55)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 82)
                    }
                    .accessibilityIdentifier("local_source_row_\(source.id)")
                    .focused($focusedSubpageItem, equals: "local_source_\(source.id)")
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
        }
        .scrollClipDisabled()
        .defaultFocus($focusedSubpageItem, "local_source_add", priority: .userInitiated)
    }

    private var localMediaSourceTypeSelectionOptions: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text("选择服务器类型")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.6))

                ForEach(Self.localSourceDisplayOrder) { kind in
                    SettingsRowButton {
                        beginConfiguringLocalSource(kind: kind, editingSource: nil)
                    } label: {
                        HStack {
                            Text(kind.displayName)
                                .font(.headline.weight(.medium))

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .accessibilityIdentifier("local_source_type_\(kind.rawValue)")
                    .focused($focusedSubpageItem, equals: "local_source_type_\(kind.rawValue)")
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
        }
        .scrollClipDisabled()
        .defaultFocus($focusedSubpageItem, "local_source_type_webdav", priority: .userInitiated)
    }

    @ViewBuilder
    private func localMediaSourceManageOptions(sourceID: Int) -> some View {
        if let source = localMediaSources.first(where: { $0.id == sourceID }) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsRowButton {
                        beginConfiguringLocalSource(kind: source.kind, editingSource: source)
                    } label: {
                        HStack {
                            Text("修改")
                                .font(.headline.weight(.medium))

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .accessibilityIdentifier("local_source_action_edit")
                    .focused($focusedSubpageItem, equals: "local_source_action_edit")

                    SettingsRowButton {
                        toggleLocalMediaSourceEnabled(source)
                    } label: {
                        HStack {
                            Text(source.isEnabled ? "禁用" : "启用")
                                .font(.headline.weight(.medium))

                            Spacer()

                            Text(source.isEnabled ? "已启用" : "已禁用")
                                .font(.callout.weight(.semibold))
                                .opacity(0.75)
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .accessibilityIdentifier("local_source_action_toggle")
                    .focused($focusedSubpageItem, equals: "local_source_action_toggle")

                    SettingsRowButton {
                        testExistingLocalMediaSource(source)
                    } label: {
                        HStack {
                            Text("测试")
                                .font(.headline.weight(.medium))

                            Spacer()

                            if isTestingLocalSource {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "network")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .disabled(isTestingLocalSource)
                    .accessibilityIdentifier("local_source_action_test")
                    .focused($focusedSubpageItem, equals: "local_source_action_test")

                    SettingsRowButton {
                        sourcePendingDeletion = source
                    } label: {
                        HStack {
                            Text("删除")
                                .font(.headline.weight(.medium))
                                .foregroundStyle(Color.red.opacity(0.95))

                            Spacer()

                            Image(systemName: "trash")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.red.opacity(0.95))
                        }
                        .padding(.horizontal, 28)
                        .frame(height: 76)
                    }
                    .accessibilityIdentifier("local_source_action_delete")
                    .focused($focusedSubpageItem, equals: "local_source_action_delete")
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 24)
            }
            .scrollClipDisabled()
            .defaultFocus($focusedSubpageItem, "local_source_action_edit", priority: .userInitiated)
        } else {
            EmptyView()
        }
    }

    private func localMediaSourceFormOptions(
        kind: LocalMediaSourceKind,
        editingSource: LocalMediaSourceConfig?
    ) -> some View {
        let canSave = SettingsValueNormalizer.canSaveLocalMediaSource(
            name: draftLocalSourceName,
            baseURL: draftLocalSourceBaseURL
        )
        let canTest = !draftLocalSourceBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isTestingLocalSource

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                SettingsFormInputRow(
                    title: "名称",
                    placeholder: "例如：客厅 NAS",
                    text: $draftLocalSourceName,
                    focusID: "local_source_form_name",
                    focusedItem: $focusedSubpageItem,
                    accessibilityIdentifier: "local_source_form_name_input"
                )

                SettingsFormInputRow(
                    title: "服务器地址",
                    placeholder: "例如：\(kind.urlPlaceholder)",
                    text: $draftLocalSourceBaseURL,
                    focusID: "local_source_form_url",
                    focusedItem: $focusedSubpageItem,
                    keyboardType: .URL,
                    accessibilityIdentifier: "local_source_form_url_input"
                )

                if kind == .webdav {
                    SettingsFormInputRow(
                        title: "用户名",
                        placeholder: "可选",
                        text: $draftLocalSourceUsername,
                        focusID: "local_source_form_username",
                        focusedItem: $focusedSubpageItem,
                        accessibilityIdentifier: "local_source_form_username_input"
                    )

                    SettingsFormInputRow(
                        title: "密码",
                        placeholder: "可选",
                        text: $draftLocalSourcePassword,
                        focusID: "local_source_form_password",
                        focusedItem: $focusedSubpageItem,
                        isSecure: true,
                        accessibilityIdentifier: "local_source_form_password_input"
                    )
                } else {
                    SettingsFormInputRow(
                        title: "API Key",
                        placeholder: "API Key / Token",
                        text: $draftLocalSourceApiKey,
                        focusID: "local_source_form_apikey",
                        focusedItem: $focusedSubpageItem,
                        accessibilityIdentifier: "local_source_form_apikey_input"
                    )
                }

                SettingsRowButton {
                    testDraftLocalMediaSource(kind: kind)
                } label: {
                    HStack {
                        Text("测试连接")
                            .font(.headline.weight(.medium))

                        Spacer()

                        if isTestingLocalSource {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "network")
                                .font(.system(size: 18, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .disabled(!canTest)
                .accessibilityIdentifier("local_source_form_test_button")
                .focused($focusedSubpageItem, equals: "local_source_form_test")
                .padding(.top, 6)

                SettingsRowButton {
                    saveDraftLocalMediaSource(kind: kind, editingSource: editingSource)
                } label: {
                    HStack {
                        Text("保存")
                            .font(.headline.weight(.medium))

                        Spacer()

                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                    }
                    .padding(.horizontal, 28)
                    .frame(height: 76)
                }
                .disabled(!canSave)
                .accessibilityIdentifier("local_source_form_save_button")
                .focused($focusedSubpageItem, equals: "local_source_form_save")
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
        }
        .scrollClipDisabled()
        .defaultFocus($focusedSubpageItem, "local_source_form_name", priority: .userInitiated)
    }

    private func sourceOrderFocusID(for name: String) -> String {
        "datasource_source_order_\(name)"
    }

    private var danmuApiSummaryLabel: String {
        guard danmakuServerProvider == .custom else {
            return DanmakuServerProvider.dandanplay.displayTitle
        }
        let trimmed = danmuApiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return DanmakuServerProvider.custom.displayTitle }
        if let url = URL(string: trimmed.contains("://") ? trimmed : "http://\(trimmed)"),
           let host = url.host, !host.isEmpty {
            if let port = url.port {
                return "\(host):\(port)"
            }
            return host
        }
        return trimmed
    }

    // Subpage: Developer Options
    private var developerOptionsSettingsOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsRowButton {
                isDebugRenderEnabled.toggle()
                TVOSMediaResolver.isDebugRenderEnabled = isDebugRenderEnabled
            } label: {
                HStack {
                    Text("CSS解析Debug模式")
                        .font(.headline.weight(.medium))

                    Spacer()

                    Text(isDebugRenderEnabled ? "开" : "关")
                        .font(.headline.weight(.semibold))
                }
                .padding(.horizontal, 28)
                .frame(height: 76)
            }
            .focused($focusedSubpageItem, equals: "developer_debug")
        }
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.3.2"
        return "AniTV V\(version)"
    }

    // Subpage: About
    private var aboutSettingsOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsRowButton {
                // Repository link
            } label: {
                HStack {
                    Text("https://github.com/moyuwangP/AniTV")
                        .font(.callout)
                        .lineLimit(1)

                    Spacer()
                }
                .padding(.horizontal, 28)
                .frame(height: 76)
            }
            .focused($focusedSubpageItem, equals: "about_repo")

            SettingsRowButton {
                // Version info
            } label: {
                HStack {
                    Text("版本号")
                        .font(.callout)

                    Spacer()

                    Text(appVersionString)
                        .font(.callout)
                }
                .padding(.horizontal, 28)
                .frame(height: 76)
            }
            .focused($focusedSubpageItem, equals: "about_version")
        }
    }

    // MARK: - Actions
    private func loadSettings() async {
        do {
            currentProfile = try await AniTVDatabase.currentUserProfile(in: database)
            searchConcurrency = try await AniTVDatabase.playbackSearchConcurrency(in: database)
            completionThreshold = try await AniTVDatabase.playbackCompletionThreshold(in: database)
            isAutoPlayNext = try await AniTVDatabase.isAutoPlayNextEnabled(in: database)
            skipOPEDMode = try await AniTVDatabase.skipOPEDMode(in: database)
            skipOPEDEndOffset = try await AniTVDatabase.skipOPEDEndOffset(in: database)
            isRememberDanmakuState = try await AniTVDatabase.isRememberDanmakuStateEnabled(in: database)
            danmakuDisplayArea = try await AniTVDatabase.danmakuDisplayArea(in: database)
            danmakuServerProvider = try await AniTVDatabase.danmakuServerProvider(in: database)
            danmuApiBaseURL = try await AniTVDatabase.danmuApiBaseURL(in: database)
            danmuApiToken = try await AniTVDatabase.danmuApiToken(in: database)
            await AniTVDatabase.syncDanmakuSettingsToUserDefaults(in: database)
            let savedOrder = try await AniTVDatabase.mediaSourceOrder(in: database)
            localMediaSources = try await AniTVDatabase.fetchLocalMediaSources(enabledOnly: false, in: database)
            let remoteConfigs = try await AniTVDatabase.fetchMediaSourceConfigs(in: database)
            let remoteNames = AnimePlayerContainerView.prioritizedMediaSourceConfigs(remoteConfigs, customOrder: [])
                .compactMap { $0.arguments?.name.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let localNames = localMediaSources
                .filter(\.isEnabled)
                .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            var combinedNames: [String] = []
            var seenNames = Set<String>()
            for name in localNames + remoteNames where seenNames.insert(name).inserted {
                combinedNames.append(name)
            }
            orderedMediaSourceNames = AnimePlayerContainerView.prioritizedByCustomOrder(
                combinedNames,
                customOrder: savedOrder,
                name: { $0 }
            )
            isHlsAdFilterEnabled = LocalHlsPlaybackPreparer.isEnabled
            if currentProfile?.isAuthenticated == true {
                nsfwDisplayMode = try await AniTVDatabase.nsfwDisplayMode(in: database)
            } else {
                nsfwDisplayMode = .off
            }
        } catch {
            print("[SettingsView] Failed to load settings: \(error)")
        }
    }

    private func refreshSubscriptionNow() {
        guard !isRefreshingSubscription else { return }
        isRefreshingSubscription = true
        subscriptionRefreshStatus = "正在刷新在线数据源订阅…"
        Task {
            do {
                _ = try await AniTVDatabase.refreshMediaSourcesIfNeeded(in: database)
                await loadSettings()
                subscriptionRefreshStatus = "订阅刷新成功，当前共 \(orderedMediaSourceNames.count) 个可用源"
            } catch {
                subscriptionRefreshStatus = "订阅刷新失败：\(error.localizedDescription)"
            }
            isRefreshingSubscription = false
        }
    }

    private func restoreSubpageFocus(
        _ focusID: String,
        alsoAfter secondaryDelay: TimeInterval? = nil,
        guardCondition: @escaping () -> Bool = { true }
    ) {
        DispatchQueue.main.async {
            guard guardCondition() else { return }
            focusedSubpageItem = focusID
        }
        if let secondaryDelay {
            DispatchQueue.main.asyncAfter(deadline: .now() + secondaryDelay) {
                guard guardCondition() else { return }
                focusedSubpageItem = focusID
            }
        }
    }

    private func refocusSubpageItem(
        _ focusID: String,
        alsoAfter secondaryDelay: TimeInterval? = nil,
        guardCondition: @escaping () -> Bool = { true }
    ) {
        focusedSubpageItem = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard guardCondition() else { return }
            focusedSubpageItem = focusID
        }
        if let secondaryDelay {
            DispatchQueue.main.asyncAfter(deadline: .now() + secondaryDelay) {
                guard guardCondition() else { return }
                focusedSubpageItem = focusID
            }
        }
    }

    private func restoreMainMenuFocus(_ target: SettingsSubpage) {
        focusedMainMenuSubpage = target
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard selectedSubpage == nil else { return }
            focusedMainMenuSubpage = target
        }
    }

    private func openSourceOrderMenuVisual(for sourceName: String) {
        isSourceOrderMenuInteractive = false
        withAnimation(.easeOut(duration: 0.16)) {
            sourceOrderMenuTarget = sourceName
        }
    }

    private func activateSourceOrderMenuFocus(for sourceName: String) {
        guard sourceOrderMenuTarget == sourceName else { return }
        isSourceOrderMenuInteractive = true
        if !isSidebarRevealLocked {
            isSidebarRevealLocked = true
        }
        if columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
        }
        if focusedOrderMenuAction != .moveToTop {
            focusedOrderMenuAction = .moveToTop
        }
        DispatchQueue.main.async {
            guard sourceOrderMenuTarget == sourceName, isSourceOrderMenuInteractive else { return }
            if focusedOrderMenuAction != .moveToTop {
                focusedOrderMenuAction = .moveToTop
            }
        }
    }

    private func dismissSourceOrderMenu(refocusing sourceName: String) {
        focusedOrderMenuAction = nil
        isSourceOrderMenuInteractive = false
        withAnimation(.easeOut(duration: 0.16)) {
            sourceOrderMenuTarget = nil
        }
        let nextLocked = (editingOrderSourceName != nil)
        if isSidebarRevealLocked != nextLocked {
            isSidebarRevealLocked = nextLocked
        }
        refocusSubpageItem(
            sourceOrderFocusID(for: sourceName),
            guardCondition: {
                selectedSubpage == .dataSource &&
                localSourceRoute == nil &&
                editingOrderSourceName == nil &&
                sourceOrderMenuTarget == nil
            }
        )
    }

    private func scheduleSourceOrderScroll(to focusID: String, delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard selectedSubpage == .dataSource, localSourceRoute == nil else { return }
            sourceOrderScrollTarget = focusID
            sourceOrderScrollToken += 1
        }
    }

    private func moveMediaSourceToTop(_ sourceName: String) {
        focusedOrderMenuAction = nil
        isSourceOrderMenuInteractive = false
        withAnimation(.easeOut(duration: 0.16)) {
            sourceOrderMenuTarget = nil
        }
        if isSidebarRevealLocked {
            isSidebarRevealLocked = false
        }

        guard let currentIndex = orderedMediaSourceNames.firstIndex(of: sourceName) else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            let item = orderedMediaSourceNames.remove(at: currentIndex)
            orderedMediaSourceNames.insert(item, at: 0)
        }
        persistCurrentMediaSourceOrder()

        let focusID = sourceOrderFocusID(for: sourceName)
        refocusSubpageItem(
            focusID,
            alsoAfter: 0.20,
            guardCondition: {
                selectedSubpage == .dataSource &&
                localSourceRoute == nil &&
                editingOrderSourceName == nil &&
                sourceOrderMenuTarget == nil
            }
        )
        scheduleSourceOrderScroll(to: focusID, delay: 0.06)
        scheduleSourceOrderScroll(to: focusID, delay: 0.20)
    }

    private func beginEditingMediaSourceOrder(_ sourceName: String) {
        focusedOrderMenuAction = nil
        isSourceOrderMenuInteractive = false
        withAnimation(.easeOut(duration: 0.16)) {
            sourceOrderMenuTarget = nil
        }

        guard orderedMediaSourceNames.contains(sourceName) else { return }
        if !isSidebarRevealLocked {
            isSidebarRevealLocked = true
        }
        if columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
        }
        editingOrderSourceName = sourceName

        let focusID = sourceOrderFocusID(for: sourceName)
        refocusSubpageItem(
            focusID,
            alsoAfter: 0.20,
            guardCondition: { editingOrderSourceName == sourceName }
        )
        scheduleSourceOrderScroll(to: focusID, delay: 0.06)
        scheduleSourceOrderScroll(to: focusID, delay: 0.20)
    }

    private func moveEditingMediaSource(_ sourceName: String, delta: Int, scrollProxy: ScrollViewProxy) {
        let focusID = sourceOrderFocusID(for: sourceName)
        guard let index = orderedMediaSourceNames.firstIndex(of: sourceName) else {
            focusedSubpageItem = focusID
            return
        }
        let targetIndex = index + delta
        guard orderedMediaSourceNames.indices.contains(targetIndex) else {
            focusedSubpageItem = focusID
            return
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            orderedMediaSourceNames.swapAt(index, targetIndex)
        }
        focusedSubpageItem = focusID
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.18)) {
                scrollProxy.scrollTo(focusID, anchor: .center)
            }
        }
    }

    private func openDropdown(_ presentation: SettingsDropdownPresentation) {
        dropdownReturnFocusID = focusedSubpageItem
        if !isSidebarRevealLocked {
            isSidebarRevealLocked = true
        }
        if columnVisibility != .detailOnly {
            columnVisibility = .detailOnly
        }
        focusedDropdownOptionIndex = presentation.selectedIndex
        withAnimation(.easeOut(duration: 0.18)) {
            activeDropdown = presentation
        }
        DispatchQueue.main.async {
            guard activeDropdown?.id == presentation.id else { return }
            if focusedDropdownOptionIndex != presentation.selectedIndex {
                focusedDropdownOptionIndex = presentation.selectedIndex
            }
        }
    }

    private func dismissActiveDropdown() {
        let returnID = dropdownReturnFocusID
        focusedDropdownOptionIndex = nil
        dropdownReturnFocusID = nil
        withAnimation(.easeOut(duration: 0.16)) {
            activeDropdown = nil
        }
        let nextLocked = (editingOrderSourceName != nil || isSourceOrderMenuInteractive)
        if isSidebarRevealLocked != nextLocked {
            isSidebarRevealLocked = nextLocked
        }
        if let returnID {
            refocusSubpageItem(
                returnID,
                guardCondition: {
                    activeDropdown == nil && sourceOrderMenuTarget == nil
                }
            )
        }
    }

    private func commitMediaSourceOrderEditing() {
        let sourceToKeepFocused = editingOrderSourceName
        editingOrderSourceName = nil
        isSidebarRevealLocked = false
        persistCurrentMediaSourceOrder()
        if let sourceToKeepFocused {
            refocusSubpageItem(
                sourceOrderFocusID(for: sourceToKeepFocused),
                guardCondition: {
                    selectedSubpage == .dataSource && localSourceRoute == nil && editingOrderSourceName == nil
                }
            )
        }
    }

    private func persistCurrentMediaSourceOrder() {
        let snapshot = orderedMediaSourceNames
        Task {
            try? await AniTVDatabase.setMediaSourceOrder(snapshot, in: database)
        }
    }

    private func testCustomDanmakuServerConnection() {
        let trimmedURL = draftDanmuApiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = draftDanmuApiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !isTestingDanmuApi else { return }

        isTestingDanmuApi = true
        danmuApiStatusMessage = "正在测试自建弹幕服务器连接…"
        Task {
            let result = await DanDanPlayAPI.shared.testConnection(
                provider: .custom,
                baseURL: trimmedURL,
                token: trimmedToken
            )
            switch result {
            case .success(let message):
                danmuApiStatusMessage = message
            case .failure(let error):
                danmuApiStatusMessage = "连接失败：\(error.localizedDescription)"
            }
            isTestingDanmuApi = false
        }
    }

    private func saveCustomDanmakuServerConfig() {
        let trimmedURL = draftDanmuApiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = draftDanmuApiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else { return }

        Task {
            let currentSavedProvider = (try? await AniTVDatabase.danmakuServerProvider(in: database)) ?? .dandanplay
            let changed = currentSavedProvider != .custom || trimmedURL != danmuApiBaseURL || trimmedToken != danmuApiToken
            try? await AniTVDatabase.setDanmakuServerProvider(.custom, in: database)
            try? await AniTVDatabase.setDanmuApiBaseURL(trimmedURL, in: database)
            try? await AniTVDatabase.setDanmuApiToken(trimmedToken, in: database)
            if changed {
                DanDanPlayCacheManager.shared.clearAllCache()
            }
            await loadSettings()
            danmuApiStatusMessage = "已保存自建弹幕服务器配置"
        }
    }

    private func beginConfiguringLocalSource(
        kind: LocalMediaSourceKind,
        editingSource: LocalMediaSourceConfig?
    ) {
        if let editingSource {
            draftLocalSourceName = editingSource.name
            draftLocalSourceBaseURL = editingSource.baseURL
            draftLocalSourceUsername = editingSource.username
            draftLocalSourcePassword = editingSource.password
            draftLocalSourceApiKey = editingSource.apiKey
        } else {
            draftLocalSourceName = ""
            draftLocalSourceBaseURL = ""
            draftLocalSourceUsername = ""
            draftLocalSourcePassword = ""
            draftLocalSourceApiKey = ""
        }
        draftLocalSourceStatusMessage = nil
        isTestingLocalSource = false
        withAnimation(.easeInOut(duration: 0.25)) {
            localSourceRoute = .configure(kind: kind, editingSource: editingSource)
        }
        restoreSubpageFocus("local_source_form_name")
    }

    private func makeDraftLocalSourceConfig(
        kind: LocalMediaSourceKind,
        editingSource: LocalMediaSourceConfig?
    ) -> LocalMediaSourceConfig {
        LocalMediaSourceConfig(
            id: editingSource?.id ?? 0,
            name: draftLocalSourceName.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: kind,
            baseURL: draftLocalSourceBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            username: kind == .webdav ? draftLocalSourceUsername.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            password: kind == .webdav ? draftLocalSourcePassword : "",
            apiKey: kind == .webdav ? "" : draftLocalSourceApiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: editingSource?.isEnabled ?? true
        )
    }

    private func testDraftLocalMediaSource(kind: LocalMediaSourceKind) {
        let draft = makeDraftLocalSourceConfig(kind: kind, editingSource: nil)
        guard !draft.baseURL.isEmpty, !isTestingLocalSource else { return }

        isTestingLocalSource = true
        draftLocalSourceStatusMessage = "正在测试连接…"
        Task {
            let result = await LocalMediaServerClient.shared.testConnection(source: draft)
            switch result {
            case .success(let message):
                draftLocalSourceStatusMessage = message
            case .failure(let error):
                draftLocalSourceStatusMessage = "连接失败：\(error.localizedDescription)"
            }
            isTestingLocalSource = false
        }
    }

    private func saveDraftLocalMediaSource(
        kind: LocalMediaSourceKind,
        editingSource: LocalMediaSourceConfig?
    ) {
        guard SettingsValueNormalizer.canSaveLocalMediaSource(
            name: draftLocalSourceName,
            baseURL: draftLocalSourceBaseURL
        ) else { return }

        let draft = makeDraftLocalSourceConfig(kind: kind, editingSource: editingSource)
        Task {
            if let editingSource {
                let updated = try? await AniTVDatabase.updateLocalMediaSource(
                    id: editingSource.id,
                    name: draft.name,
                    kind: kind,
                    baseURL: draft.baseURL,
                    username: draft.username,
                    password: draft.password,
                    apiKey: draft.apiKey,
                    in: database
                )
                await loadSettings()
                draftLocalSourceStatusMessage = nil
                localSourceStatusMessage = "已保存「\(updated?.name ?? draft.name)」"
                withAnimation(.easeInOut(duration: 0.25)) {
                    localSourceRoute = .manageSource(editingSource.id)
                }
                restoreSubpageFocus("local_source_action_edit")
            } else {
                let inserted = try? await AniTVDatabase.insertLocalMediaSource(
                    name: draft.name,
                    kind: kind,
                    baseURL: draft.baseURL,
                    username: draft.username,
                    password: draft.password,
                    apiKey: draft.apiKey,
                    isEnabled: true,
                    in: database
                )
                await loadSettings()
                draftLocalSourceStatusMessage = nil
                localSourceStatusMessage = "已添加「\(inserted?.name ?? draft.name)」"
                withAnimation(.easeInOut(duration: 0.25)) {
                    localSourceRoute = .list
                }
                if let inserted {
                    restoreSubpageFocus("local_source_\(inserted.id)")
                } else {
                    restoreSubpageFocus("local_source_add")
                }
            }
        }
    }

    private func toggleLocalMediaSourceEnabled(_ source: LocalMediaSourceConfig) {
        let nextEnabled = !source.isEnabled
        Task {
            try? await AniTVDatabase.setLocalMediaSourceEnabled(
                id: source.id,
                isEnabled: nextEnabled,
                in: database
            )
            await loadSettings()
            localSourceStatusMessage = nextEnabled
                ? "已启用「\(source.name)」"
                : "已禁用「\(source.name)」"
        }
    }

    private func testExistingLocalMediaSource(_ source: LocalMediaSourceConfig) {
        guard !isTestingLocalSource else { return }
        isTestingLocalSource = true
        localSourceStatusMessage = "正在测试「\(source.name)」…"
        Task {
            let result = await LocalMediaServerClient.shared.testConnection(source: source)
            switch result {
            case .success(let info):
                localSourceStatusMessage = "\(source.name)：\(info)"
            case .failure(let error):
                localSourceStatusMessage = "\(source.name)：\(error.localizedDescription)"
            }
            isTestingLocalSource = false
        }
    }
}

// MARK: - Focus-aware Buttons for tvOS (Pill shape Capsule)
struct SettingsRowButtonStyle: ButtonStyle {
    var enablePressScale: Bool = true

    func makeBody(configuration: SwiftUI.ButtonStyleConfiguration) -> some View {
        configuration.label
            .focusEffectDisabled(true)
            .scaleEffect(enablePressScale && configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct SettingsRowButton<Content: View>: View {
    var enablePressScale: Bool = true
    var isEditingHighlight: Bool = false
    let action: () -> Void
    @ViewBuilder let label: () -> Content

    var body: some View {
        Button(action: action) {
            SettingsRowContent(isEditingHighlight: isEditingHighlight, label: label)
        }
        .buttonStyle(SettingsRowButtonStyle(enablePressScale: enablePressScale))
    }
}

struct SettingsRowContent<Content: View>: View {
    var isEditingHighlight: Bool = false
    @ViewBuilder let label: () -> Content
    @Environment(\.isFocused) private var isFocused

    private var isHighlighted: Bool {
        isFocused || isEditingHighlight
    }

    var body: some View {
        label()
            .frame(maxWidth: .infinity)
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .background(
                Capsule()
                    .fill(isFocused ? Color.white : Color.white.opacity(0.18))
            )
            .overlay(
                Capsule()
                    .stroke(
                        isEditingHighlight ? Color.cyan : Color.clear,
                        lineWidth: 3
                    )
            )
            .scaleEffect(isHighlighted ? 1.03 : 1.0)
            .shadow(
                color: isEditingHighlight ? Color.black.opacity(0.45) : .clear,
                radius: isEditingHighlight ? 18 : 0,
                y: isEditingHighlight ? 6 : 0
            )
            .animation(.easeInOut(duration: 0.15), value: isHighlighted)
    }
}

