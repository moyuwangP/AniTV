//
//  AdvancedVideoPlayer.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/3/16.
//


import SwiftUI
import AVKit

final class AniTVPlayerViewController: AVPlayerViewController {
    var onUpArrowWhenControlsVisible: (() -> Void)?
    var onExitRequest: (() -> Void)?
    var shouldIgnoreUpArrow = false
    var isSourcePanelPresented = false

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let isMenu = presses.contains(where: { $0.type == .menu })
        let isUpArrow = presses.contains(where: { $0.type == .upArrow })

        if isMenu {
            if isSourcePanelPresented {
                super.pressesEnded(presses, with: event)
                return
            }

            if arePlaybackControlsLikelyVisible(in: view) {
                super.pressesEnded(presses, with: event)
                return
            }

            super.pressesEnded(presses, with: event)
            DispatchQueue.main.async { [weak self] in
                self?.onExitRequest?()
            }
            return
        }

        super.pressesEnded(presses, with: event)

        guard !shouldIgnoreUpArrow else { return }
        guard isUpArrow else { return }
        guard arePlaybackControlsLikelyVisible(in: view) else { return }

        DispatchQueue.main.async { [weak self] in
            self?.onUpArrowWhenControlsVisible?()
        }
    }

    private func arePlaybackControlsLikelyVisible(in rootView: UIView) -> Bool {
        let className = String(describing: type(of: rootView))
        let looksLikeControlsView =
            className.localizedCaseInsensitiveContains("transport") ||
            className.localizedCaseInsensitiveContains("control") ||
            className.localizedCaseInsensitiveContains("playback")

        if looksLikeControlsView,
           !rootView.isHidden,
           rootView.alpha > 0.01,
           rootView.bounds.width > 0,
           rootView.bounds.height > 0 {
            return true
        }

        for subview in rootView.subviews {
            if arePlaybackControlsLikelyVisible(in: subview) {
                return true
            }
        }

        return false
    }
}

fileprivate final class UpNextInfoPanelViewController: UIViewController {
    static let panelSize = CGSize(width: 1920, height: 270)

    private let hostingController: UIHostingController<AniTVCustomDropdownView>

    init(rootView: AniTVCustomDropdownView) {
        self.hostingController = UIHostingController(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
        title = String(localized: .nextUp)
        super.preferredContentSize = Self.panelSize
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredContentSize: CGSize {
        get { Self.panelSize }
        set { super.preferredContentSize = Self.panelSize }
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [hostingController.view]
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        // Keep the info tab height locked so AVInfoPanelViewController never oscillates across Up/Down transitions.
        super.preferredContentSize = Self.panelSize
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        addChild(hostingController)
        hostingController.sizingOptions = []
        hostingController.safeAreaRegions = []
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.backgroundColor = .clear
        view.addSubview(hostingController.view)

        let heightConstraint = view.heightAnchor.constraint(equalToConstant: Self.panelSize.height)
        heightConstraint.priority = UILayoutPriority(999)

        NSLayoutConstraint.activate([
            heightConstraint,
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        hostingController.didMove(toParent: self)
    }

    func update(rootView: AniTVCustomDropdownView) {
        hostingController.rootView = rootView
    }
}

struct VideoSource {
    let sourceName: String
    let resources: [VideoResource]
}

struct VideoResource {
    let resourceName: String
    let url: String
    let matchConfig: SelectorSearchConfig.MatchVideoConfig?
    let directPlayURL: URL?
    let directHeaders: [String: String]

    init(
        resourceName: String,
        url: String,
        matchConfig: SelectorSearchConfig.MatchVideoConfig? = nil,
        directPlayURL: URL? = nil,
        directHeaders: [String: String] = [:]
    ) {
        self.resourceName = resourceName
        self.url = url
        self.matchConfig = matchConfig
        self.directPlayURL = directPlayURL
        self.directHeaders = directHeaders
    }
}

struct AdvancedVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer
    let title: String
    let episodes: [BgmEpisodeInfo]
    let currentEpisode: BgmEpisodeInfo
    var availableSources: [VideoSource]
    @Binding var isSourcePanelPresented: Bool
    var danmuManager: DanmuViewManager?
    var isDanmakuAvailable: Bool = true
    var activeSkipAction: PlayerSkipContextualAction? = nil
    @Binding var isDebugOverlayPresented: Bool
    var onExitRequest: (() -> Void)? = nil
    var onSelectEpisode: ((BgmEpisodeInfo) -> Void)? = nil
    var onDanmakuToggled: ((Bool) -> Void)? = nil
    var onDanmakuDisplayAreaChanged: ((CGFloat) -> Void)? = nil
    var onPerformSkipAction: ((PlayerSkipContextualAction) -> Void)? = nil
    
    // 选中的线路回调（如果需要通知外部去切换 m3u8）
    var onSourceSelected: ((Int, Int, VideoResource) -> Void)?
    
    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        struct DetailsPanelSignature: Equatable {
            let title: String
            let episodeIDs: [Int]
            let currentEpisodeID: Int
        }

        struct TransportBarMenuSignature: Equatable {
            let isDanmakuEnabled: Bool
            let isDanmakuAvailable: Bool
            let selectedDisplayAreaMilli: Int
            let isDebugOverlayPresented: Bool
        }

        let sourcePanelModel = SourceSwitchPanelModel()
        fileprivate var detailsPanelController: UpNextInfoPanelViewController?
        var lastDetailsPanelSignature: DetailsPanelSignature?
        weak var currentDanmuManager: DanmuViewManager?
        var isDanmakuEnabled: Bool = AniTVDatabase.resolvedInitialDanmakuEnabled()
        var selectedDisplayArea: CGFloat = AniTVDatabase.resolvedInitialDanmakuDisplayArea()
        var lastAppliedContextualAction: PlayerSkipContextualAction?
        var lastAppliedTransportBarSignature: TransportBarMenuSignature?
        var onPerformSkipAction: ((PlayerSkipContextualAction) -> Void)?
        weak var controller: AVPlayerViewController?

        // MARK: - AVPlayerViewControllerDelegate
        func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool {
            return false
        }

        func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
            print("[AdvancedVideoPlayer] PiP will start")
        }

        func playerViewControllerDidStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
            print("[AdvancedVideoPlayer] PiP did start")
        }

        func playerViewController(_ playerViewController: AVPlayerViewController, failedToStartPictureInPictureWithError error: Error) {
            print("[AdvancedVideoPlayer] PiP failed to start: \(error.localizedDescription)")
        }

        func playerViewControllerWillStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
            print("[AdvancedVideoPlayer] PiP will stop")
        }

        func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
            print("[AdvancedVideoPlayer] PiP did stop")
        }

        func playerViewController(_ playerViewController: AVPlayerViewController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
            print("[AdvancedVideoPlayer] PiP restore UI requested")
            completionHandler(true)
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    private func setupDanmuManagerIfNeeded(controller: AVPlayerViewController, context: Context) {
        guard let danmuManager = danmuManager, context.coordinator.currentDanmuManager !== danmuManager else { return }
        context.coordinator.currentDanmuManager = danmuManager
        danmuManager.isEnabled = context.coordinator.isDanmakuEnabled
        danmuManager.displayArea = context.coordinator.selectedDisplayArea
        if let overlayView = controller.contentOverlayView {
            print("[AdvancedVideoPlayer] Attaching danmuManager to contentOverlayView with bounds: \(overlayView.bounds)")
            danmuManager.setup(with: player, in: overlayView)
        } else {
            print("[AdvancedVideoPlayer] Warning: contentOverlayView is nil")
        }
    }
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AniTVPlayerViewController()
        controller.player = player
        controller.delegate = context.coordinator
        controller.allowsPictureInPicturePlayback = true
        context.coordinator.controller = controller
        controller.appliesPreferredDisplayCriteriaAutomatically = false
        controller.showsPlaybackControls = !isSourcePanelPresented
        controller.shouldIgnoreUpArrow = isSourcePanelPresented
        controller.isSourcePanelPresented = isSourcePanelPresented
        controller.onExitRequest = onExitRequest
        controller.onUpArrowWhenControlsVisible = {
            guard !isSourcePanelPresented else { return }
            isSourcePanelPresented = true
        }
        let detailsSignature = Coordinator.DetailsPanelSignature(
            title: title,
            episodeIDs: episodes.map(\.id),
            currentEpisodeID: currentEpisode.id
        )
        let detailsPanelController = UpNextInfoPanelViewController(
            rootView: AniTVCustomDropdownView(
                title: title,
                episodes: episodes,
                currentEpisode: currentEpisode,
                onSelectEpisode: onSelectEpisode
            )
        )
        context.coordinator.detailsPanelController = detailsPanelController
        context.coordinator.lastDetailsPanelSignature = detailsSignature

        context.coordinator.sourcePanelModel.update(sources: availableSources, onSourceSelected: onSourceSelected)
        controller.customInfoViewControllers = [detailsPanelController]
        
        let startOverAction = UIAction(
                title: "从头开始", // 或者 "从头播放"
                image: UIImage(systemName: "arrow.counterclockwise") // 苹果原生常用的重播图标
            ) { _ in
                // 核心逻辑：将播放器的进度拨回起点，并确保继续播放
                controller.player?.seek(to: .zero)
                controller.player?.play()
            }
        
        let favoriteAction = UIAction(
            title: "加入追番",
            image: UIImage(systemName: "heart.fill")
        ) { _ in
            print("触发了追番逻辑！")
        }
        
        controller.loadViewIfNeeded()
        setupDanmuManagerIfNeeded(controller: controller, context: context)
        
        controller.infoViewActions = [startOverAction, favoriteAction]
        context.coordinator.onPerformSkipAction = onPerformSkipAction
        applyContextualSkipAction(to: controller, context: context)
        applyTransportBarMenuItemsIfNeeded(to: controller, context: context, force: true)
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
        uiViewController.delegate = context.coordinator
        uiViewController.allowsPictureInPicturePlayback = true
        context.coordinator.controller = uiViewController
        context.coordinator.onPerformSkipAction = onPerformSkipAction
        if let controller = uiViewController as? AniTVPlayerViewController {
            uiViewController.showsPlaybackControls = !isSourcePanelPresented
            controller.shouldIgnoreUpArrow = isSourcePanelPresented
            controller.isSourcePanelPresented = isSourcePanelPresented
            controller.onExitRequest = onExitRequest
            controller.onUpArrowWhenControlsVisible = {
                guard !isSourcePanelPresented else { return }
                isSourcePanelPresented = true
            }
            setupDanmuManagerIfNeeded(controller: controller, context: context)
        }
        let detailsSignature = Coordinator.DetailsPanelSignature(
            title: title,
            episodeIDs: episodes.map(\.id),
            currentEpisodeID: currentEpisode.id
        )
        if context.coordinator.lastDetailsPanelSignature != detailsSignature {
            context.coordinator.lastDetailsPanelSignature = detailsSignature
            context.coordinator.detailsPanelController?.update(
                rootView: AniTVCustomDropdownView(
                    title: title,
                    episodes: episodes,
                    currentEpisode: currentEpisode,
                    onSelectEpisode: onSelectEpisode
                )
            )
        }
        context.coordinator.sourcePanelModel.update(sources: availableSources, onSourceSelected: onSourceSelected)
        applyContextualSkipAction(to: uiViewController, context: context)
        applyTransportBarMenuItemsIfNeeded(to: uiViewController, context: context)
    }

    private func applyTransportBarMenuItemsIfNeeded(
        to uiViewController: AVPlayerViewController,
        context: Context,
        force: Bool = false
    ) {
        let signature = Coordinator.TransportBarMenuSignature(
            isDanmakuEnabled: context.coordinator.isDanmakuEnabled,
            isDanmakuAvailable: isDanmakuAvailable,
            selectedDisplayAreaMilli: Int((context.coordinator.selectedDisplayArea * 1000).rounded()),
            isDebugOverlayPresented: isDebugOverlayPresented
        )
        guard force || context.coordinator.lastAppliedTransportBarSignature != signature else { return }
        context.coordinator.lastAppliedTransportBarSignature = signature
        uiViewController.transportBarCustomMenuItems = buildTransportBarMenuItems(
            uiViewController: uiViewController,
            context: context
        )
    }

    private func buildTransportBarMenuItems(uiViewController: AVPlayerViewController, context: Context) -> [UIMenuElement] {
        [
            getSourcePanelAction(),
            getDanmakuMenu(uiViewController: uiViewController, context: context),
            getDebugInfoAction()
        ]
    }

    private func applyContextualSkipAction(to controller: AVPlayerViewController, context: Context) {
        let effectiveAction = isSourcePanelPresented ? nil : activeSkipAction
        guard context.coordinator.lastAppliedContextualAction != effectiveAction else { return }
        context.coordinator.lastAppliedContextualAction = effectiveAction

        if let action = effectiveAction {
            let uiAction = UIAction(
                title: action.title,
                image: nil
            ) { [weak coordinator = context.coordinator] _ in
                coordinator?.onPerformSkipAction?(action)
            }
            controller.contextualActions = [uiAction]
        } else {
            controller.contextualActions = []
        }
    }

    private func getDanmakuMenu(uiViewController: AVPlayerViewController, context: Context) -> UIMenu {
        let isEnabled = context.coordinator.isDanmakuEnabled && isDanmakuAvailable
        let currentArea = context.coordinator.selectedDisplayArea
        
        let toggleAction = UIAction(
            title: isDanmakuAvailable ? "弹幕开关" : "获取弹幕失败",
            attributes: isDanmakuAvailable ? [] : [.disabled],
            state: isEnabled ? .on : .off
        ) { _ in
            guard isDanmakuAvailable else { return }
            context.coordinator.isDanmakuEnabled.toggle()
            let newEnabled = context.coordinator.isDanmakuEnabled
            (context.coordinator.currentDanmuManager ?? danmuManager)?.isEnabled = newEnabled
            onDanmakuToggled?(newEnabled)
            applyTransportBarMenuItemsIfNeeded(
                to: uiViewController,
                context: context,
                force: true
            )
        }
        
        let areaOptions: [(title: String, area: CGFloat)] = [
            ("全屏", 1.0),
            ("3/4", 0.75),
            ("1/2", 0.5),
            ("1/4", 0.25),
            ("1/8", 0.125)
        ]
        
        let areaActions = areaOptions.map { item in
            UIAction(
                title: item.title,
                attributes: isDanmakuAvailable ? [] : [.disabled],
                state: (abs(currentArea - item.area) < 0.01) ? .on : .off
            ) { _ in
                guard isDanmakuAvailable else { return }
                context.coordinator.selectedDisplayArea = item.area
                (context.coordinator.currentDanmuManager ?? danmuManager)?.displayArea = item.area
                onDanmakuDisplayAreaChanged?(item.area)
                applyTransportBarMenuItemsIfNeeded(
                    to: uiViewController,
                    context: context,
                    force: true
                )
            }
        }
        
        let submenu = UIMenu(
            title: "弹幕区域",
            options: [.displayInline, .singleSelection],
            children: areaActions
        )
        
        let image = UIImage(systemName: isEnabled ? "text.bubble.fill" : "text.bubble")
        
        return UIMenu(
            title: "弹幕",
            image: image,
            children: [toggleAction, submenu]
        )
    }

    private func getSourcePanelAction() -> UIAction {
        UIAction(
            title: "线路",
            image: UIImage(systemName: "list.bullet.rectangle")
        ) { _ in
            isSourcePanelPresented.toggle()
        }
    }

    private func getDebugInfoAction() -> UIAction {
        UIAction(
            title: "Debug",
            image: UIImage(systemName: "apple.terminal"),
            state: isDebugOverlayPresented ? .on : .off
        ) { _ in
            isDebugOverlayPresented.toggle()
        }
    }
}
