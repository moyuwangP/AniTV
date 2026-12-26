//
//  VerticalScrollViewInteractionBridge.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/12/27.
//

import SwiftUI
import UIKit

struct VerticalScrollViewInteractionBridge: UIViewRepresentable {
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

final class InteractionBridgeView: UIView {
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
