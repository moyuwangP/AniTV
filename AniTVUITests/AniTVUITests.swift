//
//  AniTVUITests.swift
//  AniTVUITests
//
//  Created by Feiran Yang on 2026/2/10.
//

import XCTest

final class AniTVUITests: XCTestCase {
    private let remote = XCUIRemote.shared

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSettingsDropdownsAndDanmakuEmbyInputs() throws {
        let app = launchAppAndReachSettings()

        // Enter "播放器与弹幕"
        let playerAndDanmakuBtn = app.buttons["settings_subpage_播放器与弹幕"]
        XCTAssertTrue(playerAndDanmakuBtn.waitForExistence(timeout: 8))
        focusElement(playerAndDanmakuBtn, direction: .down, maxSteps: 8)
        remote.press(.select)

        // Optimization #3: 3+ option settings open pure SwiftUI dropdown overlay, focus selected option,
        // and immediately reopen on the 1st OK press after closing via Menu
        let thresholdDropdown = app.buttons["settings_completion_threshold_dropdown"]
        XCTAssertTrue(thresholdDropdown.waitForExistence(timeout: 6))
        // Default focus starts on 自动标记为看过; ensure focused without overshooting
        focusElementIfNeeded(thresholdDropdown, direction: .down, maxSteps: 2)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("90%", in: app).waitForExistence(timeout: 3))
        XCTAssertTrue(menuOptionCell("95%", in: app).exists)
        usleep(180_000)
        XCTAssertTrue(isMenuOptionFocused("90%", in: app), "Expected dropdown to initially focus current option 90%")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_ui_dropdown_focus.png")
        )

        // Close dropdown with Menu -> verify focus returns and VERY 1st OK press reopens immediately!
        remote.press(.menu)
        usleep(250_000)
        XCTAssertFalse(menuOptionCell("90%", in: app).exists)
        XCTAssertTrue(isFocused(thresholdDropdown), "Expected focus to return to dropdown row after closing with Menu")
        remote.press(.select)
        XCTAssertTrue(
            menuOptionCell("90%", in: app).waitForExistence(timeout: 3),
            "Expected 1st OK press after closing dropdown via Menu to immediately reopen dropdown"
        )
        usleep(180_000)
        XCTAssertTrue(isMenuOptionFocused("90%", in: app))

        focusAndSelectMenuOption("85%", in: app)
        XCTAssertEqual(thresholdDropdown.value as? String, "85%")
        XCTAssertTrue(isFocused(thresholdDropdown))

        // Reopen immediately with 1 OK press and verify focus starts on 85%, then restore 90%
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("85%", in: app).waitForExistence(timeout: 3))
        usleep(180_000)
        XCTAssertTrue(isMenuOptionFocused("85%", in: app), "Expected reopened dropdown to initially focus current option 85%")
        focusAndSelectMenuOption("90%", in: app)
        XCTAssertEqual(thresholdDropdown.value as? String, "90%")

        // Verify 跳过片头片尾 dropdown (3 rows down from 自动标记为看过: 自动连播 -> 过滤切片广告 -> 跳过片头片尾)
        let skipModeDropdown = app.buttons["settings_skip_oped_dropdown"]
        XCTAssertTrue(skipModeDropdown.waitForExistence(timeout: 4))
        focusElementIfNeeded(skipModeDropdown, direction: .down, maxSteps: 5)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("自动跳过", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(menuOptionCell("关闭", in: app).exists)
        remote.press(.menu)
        usleep(250_000)

        // Verify 跳过落点 dropdown
        let skipOffsetDropdown = app.buttons["settings_skip_oped_offset_dropdown"]
        XCTAssertTrue(skipOffsetDropdown.waitForExistence(timeout: 4))
        focusElementIfNeeded(skipOffsetDropdown, direction: .down, maxSteps: 3)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("跳到结束", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(menuOptionCell("结束前 5 秒", in: app).exists)
        remote.press(.menu)
        usleep(250_000)

        // Verify 默认弹幕区域 dropdown
        let areaDropdown = app.buttons["settings_danmaku_area_dropdown"]
        XCTAssertTrue(areaDropdown.waitForExistence(timeout: 4))
        focusElementIfNeeded(areaDropdown, direction: .down, maxSteps: 4)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("全屏", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(menuOptionCell("1/8", in: app).exists)
        remote.press(.menu)
        usleep(250_000)

        // Optimization #1: Custom Danmaku Server Emby-style form inputs
        let danmakuConfigBtn = app.buttons["danmaku_api_config_button"]
        XCTAssertTrue(danmakuConfigBtn.waitForExistence(timeout: 4))
        focusElementIfNeeded(danmakuConfigBtn, direction: .down, maxSteps: 3)
        remote.press(.select)

        let providerDropdown = app.buttons["danmaku_server_provider_dropdown"]
        XCTAssertTrue(providerDropdown.waitForExistence(timeout: 5))
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("自建弹幕服务器", in: app).waitForExistence(timeout: 4))
        focusAndSelectMenuOption("自建弹幕服务器", in: app)

        let urlField = app.buttons["danmaku_server_url_input"]
        let tokenField = app.buttons["danmaku_server_token_input"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        XCTAssertTrue(tokenField.exists)
        XCTAssertTrue(app.staticTexts["服务器地址"].exists)
        XCTAssertTrue(app.staticTexts["Access Token"].exists)

        // Move focus onto URL field and capture visual verification screenshot
        focusElementIfNeeded(urlField, direction: .down, maxSteps: 3)
        XCTAssertTrue(isFocused(urlField))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_ui_danmaku_form.png")
        )

        // Restore provider to official 弹弹 play
        focusElementIfNeeded(providerDropdown, direction: .up, maxSteps: 3)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("弹弹 play", in: app).waitForExistence(timeout: 4))
        focusAndSelectMenuOption("弹弹 play", in: app)
    }

    @MainActor
    func testDataSourceDropdownLocalSourceSubmenusAndOrderLock() throws {
        let app = launchAppAndReachSettings()

        // Enter "数据源" with ONE single OK press
        let dataSourceBtn = app.buttons["settings_subpage_数据源"]
        XCTAssertTrue(dataSourceBtn.waitForExistence(timeout: 8))
        focusElement(dataSourceBtn, direction: .down, maxSteps: 8)
        XCTAssertTrue(isFocused(dataSourceBtn))
        remote.press(.select)

        // Verify local_sources is immediately focused, then test back -> re-enter with 1 OK press
        let localSourcesBtnInitial = app.buttons["datasource_local_sources_button"]
        XCTAssertTrue(localSourcesBtnInitial.waitForExistence(timeout: 6))
        usleep(200_000)
        XCTAssertTrue(isFocused(localSourcesBtnInitial), "Expected 数据源 first item focused immediately after 1 OK press")
        remote.press(.menu)
        XCTAssertTrue(dataSourceBtn.waitForExistence(timeout: 4))
        usleep(200_000)
        XCTAssertTrue(isFocused(dataSourceBtn), "Expected settings_subpage_数据源 focused immediately on back")
        remote.press(.select)
        XCTAssertTrue(localSourcesBtnInitial.waitForExistence(timeout: 6))
        usleep(200_000)
        XCTAssertTrue(isFocused(localSourcesBtnInitial), "Expected 1 OK press on 数据源 to enter and focus 本地媒体源")

        // Optimization #3: 播放查询并发数 dropdown
        let concurrencyDropdown = app.buttons["settings_search_concurrency_dropdown"]
        XCTAssertTrue(concurrencyDropdown.waitForExistence(timeout: 6))
        focusElementIfNeeded(concurrencyDropdown, direction: .down, maxSteps: 2)
        remote.press(.select)
        XCTAssertTrue(menuOptionCell("10", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(menuOptionCell("1", in: app).exists)
        remote.press(.menu)
        usleep(250_000)

        // Optimization #4: Local media source submenus (WebDAV / Jellyfin / Emby)
        let localSourcesBtn = app.buttons["datasource_local_sources_button"]
        focusElementIfNeeded(localSourcesBtn, direction: .up, maxSteps: 2)
        XCTAssertTrue(isFocused(localSourcesBtn))
        remote.press(.select)

        let addButton = app.buttons["local_source_add_button"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        usleep(200_000)
        XCTAssertTrue(isFocused(addButton), "Expected 1 OK press on 本地媒体源 to focus 添加本地媒体源")
        remote.press(.select)

        // Verify server type submenu (WebDAV / Jellyfin / Emby)
        let webdavTypeBtn = app.buttons["local_source_type_webdav"]
        let jellyfinTypeBtn = app.buttons["local_source_type_jellyfin"]
        let embyTypeBtn = app.buttons["local_source_type_emby"]
        XCTAssertTrue(webdavTypeBtn.waitForExistence(timeout: 5))
        XCTAssertTrue(jellyfinTypeBtn.exists)
        XCTAssertTrue(embyTypeBtn.exists)
        XCTAssertTrue(webdavTypeBtn.frame.minY < jellyfinTypeBtn.frame.minY)
        XCTAssertTrue(jellyfinTypeBtn.frame.minY < embyTypeBtn.frame.minY)

        // Check Jellyfin form fields
        focusElementIfNeeded(jellyfinTypeBtn, direction: .down, maxSteps: 3)
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["添加 Jellyfin"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["local_source_form_name_input"].exists)
        XCTAssertTrue(app.buttons["local_source_form_url_input"].exists)
        XCTAssertTrue(app.buttons["local_source_form_apikey_input"].exists)
        remote.press(.menu)
        XCTAssertTrue(webdavTypeBtn.waitForExistence(timeout: 4))

        // Enter WebDAV configuration form
        focusElementIfNeeded(webdavTypeBtn, direction: .up, maxSteps: 3)
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["添加 WebDAV"].waitForExistence(timeout: 4))

        let nameField = app.buttons["local_source_form_name_input"]
        let urlField = app.buttons["local_source_form_url_input"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 4))
        XCTAssertTrue(urlField.exists)
        XCTAssertTrue(app.buttons["local_source_form_username_input"].exists)
        XCTAssertTrue(app.buttons["local_source_form_password_input"].exists)

        // Fill Name & URL via tvOS alert editor
        enterTextInTVOSField(nameField, text: "UITest WebDAV", in: app)
        focusElementIfNeeded(urlField, direction: .down, maxSteps: 3)
        enterTextInTVOSField(urlField, text: "http://127.0.0.1:5244/dav", in: app)

        // Save WebDAV source
        let saveBtn = app.buttons["local_source_form_save_button"]
        focusElementIfNeeded(saveBtn, direction: .down, maxSteps: 6)
        XCTAssertTrue(saveBtn.isEnabled)
        remote.press(.select)

        // Back in list -> open newly added source management submenu
        let createdRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'UITest WebDAV'")).firstMatch
        XCTAssertTrue(createdRow.waitForExistence(timeout: 6))
        focusElementIfNeeded(createdRow, direction: .down, maxSteps: 10)
        remote.press(.select)

        // Verify 4 management options in exact order: 修改, 禁用/启用, 测试, 删除
        let editAction = app.buttons["local_source_action_edit"]
        let toggleAction = app.buttons["local_source_action_toggle"]
        let testAction = app.buttons["local_source_action_test"]
        let deleteAction = app.buttons["local_source_action_delete"]
        XCTAssertTrue(editAction.waitForExistence(timeout: 5))
        XCTAssertTrue(toggleAction.exists)
        XCTAssertTrue(testAction.exists)
        XCTAssertTrue(deleteAction.exists)
        XCTAssertTrue(editAction.frame.minY < toggleAction.frame.minY)
        XCTAssertTrue(toggleAction.frame.minY < testAction.frame.minY)
        XCTAssertTrue(testAction.frame.minY < deleteAction.frame.minY)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_ui_local_manage.png")
        )

        // Enter 修改 submenu and verify pre-filled values
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["修改 WebDAV"].waitForExistence(timeout: 5))
        let editNameField = app.buttons["local_source_form_name_input"]
        let editURLField = app.buttons["local_source_form_url_input"]
        XCTAssertEqual(editNameField.value as? String, "UITest WebDAV")
        XCTAssertEqual(editURLField.value as? String, "http://127.0.0.1:5244/dav")

        // Return to manage menu -> toggle 禁用 -> 启用
        remote.press(.menu)
        XCTAssertTrue(toggleAction.waitForExistence(timeout: 4))
        focusElementIfNeeded(toggleAction, direction: .down, maxSteps: 3)
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["已禁用"].waitForExistence(timeout: 4))
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["已启用"].waitForExistence(timeout: 4))

        // Delete the test source cleanly
        focusElementIfNeeded(deleteAction, direction: .down, maxSteps: 4)
        remote.press(.select)
        let confirmDelete = app.alerts["删除本地媒体源"].buttons["删除"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 4))
        focusAlertConfirmButton(titled: "删除", in: app)
        remote.press(.select)
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))

        // Return to 数据源 page and verify Optimization #2 + TVSourceOrderRow press/overlay menu behavior
        remote.press(.menu)
        XCTAssertTrue(localSourcesBtn.waitForExistence(timeout: 5))
        let row0 = app.buttons["datasource_source_row_0"]
        XCTAssertTrue(row0.waitForExistence(timeout: 4), "Expected at least one video source row")
        let row1 = app.buttons["datasource_source_row_1"]
        let row2 = app.buttons["datasource_source_row_2"]
        let moveTopBtn = app.buttons["source_order_menu_move_top"]
        let editOrderBtn = app.buttons["source_order_menu_edit_order"]
        let editingBanner = app.staticTexts["上下键调整 · 确认或返回保存"]

        if row1.exists {
            // 1. Long-press row 1 -> overlay opens with 移到第一位 focused -> Menu closes -> row stays focused & width unshrunk
            focusElementIfNeeded(row1, direction: .down, maxSteps: 6)
            remote.press(.select, forDuration: 0.8)
            XCTAssertTrue(moveTopBtn.waitForExistence(timeout: 3))
            usleep(180_000)
            XCTAssertTrue(isFocused(moveTopBtn), "Expected 移到第一位 to receive initial overlay focus")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_ui_source_order_menu.png")
            )

            remote.press(.menu)
            usleep(250_000)
            XCTAssertFalse(moveTopBtn.exists)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_ui_after_longpress_cancel.png")
            )
            XCTAssertTrue(isFocused(row1), "Expected row1 to regain white focus after closing overlay")
            if row2.exists {
                XCTAssertEqual(row0.frame.width, row2.frame.width, accuracy: 2.0)
            }
            XCTAssertGreaterThanOrEqual(row1.frame.width, row0.frame.width - 2.0)

            // 2. Immediately 1st long-press after closing menu -> Down -> 1st OK enters editing -> 1st OK commits
            remote.press(.select, forDuration: 0.8)
            XCTAssertTrue(
                moveTopBtn.waitForExistence(timeout: 3),
                "Expected 1st long-press after closing menu to open overlay"
            )
            usleep(180_000)
            XCTAssertTrue(isFocused(moveTopBtn))
            remote.press(.down)
            usleep(150_000)
            XCTAssertTrue(isFocused(editOrderBtn), "Expected 编辑顺序 to gain focus on 1st Down")
            remote.press(.select)
            XCTAssertTrue(editingBanner.waitForExistence(timeout: 3), "Expected 1st OK press on 编辑顺序 to enter edit mode immediately")

            usleep(200_000)
            remote.press(.select)
            usleep(250_000)
            XCTAssertFalse(editingBanner.exists, "Expected 1st OK press after entering edit mode to commit immediately")
            XCTAssertTrue(isFocused(row1), "Expected row1 to remain focused after committing edit mode")

            // 3. Immediately 1st long-press after exiting edit mode -> IMMEDIATE 1st OK press on default focused 移到第一位
            remote.press(.select, forDuration: 0.8)
            XCTAssertTrue(
                moveTopBtn.waitForExistence(timeout: 3),
                "Expected 1st long-press after exiting edit mode to open overlay"
            )
            usleep(180_000)
            XCTAssertTrue(isFocused(moveTopBtn), "Expected 移到第一位 to be focused immediately after release")
            remote.press(.select)
            usleep(350_000)
            XCTAssertFalse(moveTopBtn.exists, "Expected 1st OK press inside newly opened overlay to trigger 移到第一位 immediately")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_ui_after_move_top.png")
            )
            XCTAssertTrue(isFocused(row0), "Expected moved row0 to regain white focus after 移到第一位")
            if row2.exists {
                XCTAssertEqual(row1.frame.width, row2.frame.width, accuracy: 2.0)
                XCTAssertGreaterThanOrEqual(row0.frame.width, row2.frame.width - 2.0)
            } else {
                XCTAssertGreaterThanOrEqual(row0.frame.width, row1.frame.width - 2.0)
            }

            // 4. Long-press row 1 -> 编辑顺序 -> Up x5 (Sidebar lock) -> 1st OK press commits
            focusElementIfNeeded(row1, direction: .down, maxSteps: 3)
            remote.press(.select, forDuration: 0.8)
            XCTAssertTrue(moveTopBtn.waitForExistence(timeout: 3))
            usleep(180_000)
            remote.press(.down)
            usleep(150_000)
            remote.press(.select)
            XCTAssertTrue(editingBanner.waitForExistence(timeout: 3))
            for _ in 0..<5 {
                remote.press(.up)
                usleep(180_000)
            }
            XCTAssertTrue(editingBanner.exists)
            XCTAssertFalse(app.buttons["搜索"].exists && app.buttons["搜索"].isHittable)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_ui_order_lock.png")
            )
            remote.press(.select)
            usleep(250_000)
            XCTAssertFalse(editingBanner.exists)
        }
    }

    @MainActor
    func testSidebarProfileButtonOpensLoginWhenLoggedOut() throws {
        let app = XCUIApplication()
        app.launch()

        // Pass OOBE if simulator has no profile yet
        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.buttons["settings_subpage_个人资料"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists || app.buttons["设置"].exists {
                break
            }
            usleep(300_000)
        }

        // Wait until Home or Sidebar is ready
        let readyDeadline = Date().addingTimeInterval(40)
        while Date() < readyDeadline {
            if app.buttons["首页"].exists || app.staticTexts["继续观看"].exists || app.buttons["设置"].exists {
                break
            }
            usleep(300_000)
        }

        revealSidebar(in: app)

        let profileTarget = findSidebarProfileTarget(in: app)
        XCTAssertTrue(profileTarget.waitForExistence(timeout: 5), "Expected sidebar_profile_button to exist")

        focusElement(profileTarget, direction: .up, maxSteps: 10)
        XCTAssertTrue(isFocused(profileTarget), "Expected sidebar_profile_button to receive focus")
        usleep(300_000)

        // If simulator currently has an authenticated user, log out first via Settings -> 个人资料
        if app.staticTexts["已登录"].exists {
            let settingsSidebarBtn = app.buttons["设置"]
            XCTAssertTrue(settingsSidebarBtn.waitForExistence(timeout: 5))
            focusElement(settingsSidebarBtn, direction: .down, maxSteps: 10)
            remote.press(.select)
            usleep(300_000)
            remote.press(.right)
            usleep(300_000)

            let profileSubpageBtn = app.buttons["settings_subpage_个人资料"]
            XCTAssertTrue(profileSubpageBtn.waitForExistence(timeout: 5))
            focusElement(profileSubpageBtn, direction: .up, maxSteps: 8)
            remote.press(.select)
            usleep(250_000)

            let logoutBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS '退出登录'")).firstMatch
            XCTAssertTrue(logoutBtn.waitForExistence(timeout: 5))
            focusElement(logoutBtn, direction: .down, maxSteps: 8)
            remote.press(.select)
            selectDialogButton(titled: "退出登录", in: app)
            usleep(500_000)

            revealSidebar(in: app)
            let refreshedProfileTarget = findSidebarProfileTarget(in: app)
            focusElement(refreshedProfileTarget, direction: .up, maxSteps: 10)
            XCTAssertTrue(isFocused(refreshedProfileTarget), "Expected sidebar_profile_button to receive focus after logout")
            usleep(300_000)
        }

        XCTAssertTrue(app.staticTexts["登录"].waitForExistence(timeout: 3), "Expected focused sidebar profile button to show '登录' when logged out")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_sidebar_profile_focused.png")
        )

        remote.press(.select)

        XCTAssertTrue(
            app.staticTexts["连接至 Bangumi"].waitForExistence(timeout: 5),
            "Expected pressing Select on focused sidebar profile button to open OOBEProfileSetupView"
        )
        XCTAssertTrue(app.buttons["用 Apple 设备登录"].exists)
        XCTAssertTrue(app.buttons["作为游客继续"].exists)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_sidebar_login_opened.png")
        )

        remote.press(.menu)
        let dismissDeadline = Date().addingTimeInterval(3)
        while Date() < dismissDeadline && app.staticTexts["连接至 Bangumi"].exists {
            usleep(150_000)
        }
        XCTAssertFalse(app.staticTexts["连接至 Bangumi"].exists, "Expected login sheet to dismiss on Menu press")
    }

    @MainActor
    func testAnimeDetailHeroAndEpisodeStageNavigation() throws {
        let app = XCUIApplication()
        app.launch()

        // Handle OOBE if simulator has no profile yet
        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        // Wait until Home is ready
        let readyDeadline = Date().addingTimeInterval(40)
        while Date() < readyDeadline {
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        // Open anime 7843 (魔法禁书目录 第二季: 24 episodes + related + cast + staff + comments)
        app.open(URL(string: "anitv://anime/7843")!)

        let playButton = app.buttons["detail_hero_play_button"].firstMatch
        let episodesReadyMarker = app.descendants(matching: .any)["detail_episodes_ready"].firstMatch
        let ep0 = app.buttons["detail_episode_card_0"].firstMatch
        let ep6 = app.buttons["detail_episode_card_6"].firstMatch

        XCTAssertTrue(playButton.waitForExistence(timeout: 20), "Expected Hero play button to appear")
        XCTAssertTrue(episodesReadyMarker.waitForExistence(timeout: 20), "Expected episodes to finish loading")
        XCTAssertTrue(ep0.waitForExistence(timeout: 10), "Expected episode 0 card to be mounted")

        // Allow initial Hero focus & TMDB backdrop/logo to settle
        usleep(1_000_000)
        XCTAssertTrue(isFocused(playButton), "Expected Hero play button to hold initial focus")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_detail_1_hero.png")
        )

        // Cycle 1: Down -> Episode stage (Hero slides off-screen smoothly)
        remote.press(.down)
        usleep(800_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_detail_2_episodes.png")
        )
        let focusedSummary = app.descendants(matching: .any)
            .matching(NSPredicate(format: "hasFocus == true"))
            .allElementsBoundByIndex
            .map { "\($0.elementType.rawValue):\($0.identifier):\($0.label)" }
        XCTAssertFalse(isFocused(playButton), "Expected Hero play button to lose focus after moving down; focused=\(focusedSummary)")
        XCTAssertTrue(isFocused(ep0), "Expected episode 0 card to gain focus after moving down from Hero; focused=\(focusedSummary)")

        // Move right 6 times to ep6 (scrolls horizontal episode shelf past first page!)
        for _ in 0..<6 {
            remote.press(.right)
            usleep(280_000)
        }
        usleep(450_000)
        let ep6FocusedSummary = app.descendants(matching: .any)
            .matching(NSPredicate(format: "hasFocus == true"))
            .allElementsBoundByIndex
            .map { "\($0.elementType.rawValue):\($0.identifier):\($0.label)" }
        XCTAssertTrue(ep6.waitForExistence(timeout: 3), "Expected episode 6 card to exist")
        XCTAssertFalse(ep0.exists && isFocused(ep0), "Expected focus to move past episode 0")
        XCTAssertTrue(isFocused(ep6), "Expected focus on episode 6 before testing UP return; focused=\(ep6FocusedSummary)")

        // Critical regression check: Pressing UP from scrolled non-first episode (ep6) must return directly to Hero playButton!
        remote.press(.up)
        usleep(800_000)
        XCTAssertFalse(ep0.exists && isFocused(ep0), "Expected UP from ep6 NOT to jump sideways to ep0")
        XCTAssertFalse(ep6.exists && isFocused(ep6), "Expected ep6 to lose focus when returning to Hero")
        XCTAssertTrue(isFocused(playButton), "Expected UP from scrolled episode card to return focus to Hero playButton")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_detail_3_back_to_hero.png")
        )

        // Cycle 2: Verify repeated Hero <-> Episode transitions remain responsive & keep scrolled position
        remote.press(.down)
        usleep(800_000)
        XCTAssertTrue(isFocused(ep6) || !isFocused(playButton), "Expected 2nd Down transition to focus episode list cleanly")
        XCTAssertTrue(isFocused(ep6), "Expected 2nd Down transition to resume at ep6")
        remote.press(.right)
        usleep(350_000)
        remote.press(.up)
        usleep(800_000)
        XCTAssertTrue(isFocused(playButton), "Expected 2nd UP transition from non-first episode to return to Hero playButton")

        // Cycle 3: Enter detail stage and press Down again to scroll centered Logo upward off-screen
        remote.press(.down)
        usleep(800_000)
        remote.press(.down)
        usleep(800_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_detail_4_scrolled_down.png")
        )

        // Cycle 4: Open a related anime from scrolled 关联条目, press Menu to pop back, and verify return lands back on 关联条目 (NOT Hero!)
        let related0 = app.buttons["detail_related_card_0"].firstMatch
        XCTAssertTrue(related0.waitForExistence(timeout: 5), "Expected first related subject card to exist")
        for _ in 0..<8 {
            if isFocused(related0) { break }
            remote.press(.left)
            usleep(260_000)
        }
        XCTAssertTrue(isFocused(related0), "Expected focus on first related subject card before opening it")
        remote.press(.select)

        let pushedHeroTitle = app.staticTexts
            .matching(NSPredicate(format: "identifier == 'detail_hero_title' AND label == %@", "魔法禁书目录 第三季"))
            .firstMatch
        XCTAssertTrue(pushedHeroTitle.waitForExistence(timeout: 15), "Expected pushed related anime detail screen to appear")
        usleep(600_000)

        remote.press(.menu)
        let originalHeroTitle = app.staticTexts
            .matching(NSPredicate(format: "identifier == 'detail_hero_title' AND label == %@", "魔法禁书目录 第二季"))
            .firstMatch
        XCTAssertTrue(originalHeroTitle.waitForExistence(timeout: 8), "Expected Menu press to pop back to original anime detail screen")
        usleep(900_000)
        XCTAssertFalse(pushedHeroTitle.exists, "Expected Menu press to pop back from pushed anime detail screen")
        XCTAssertFalse(isFocused(playButton), "Expected returning from pushed page NOT to reset to Hero playButton")
        XCTAssertTrue(isFocused(related0), "Expected returning from pushed page to restore focus on exact 关联条目 card")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_detail_5_returned_from_related.png")
        )

        // Verify UP from returned 关联条目 still goes back to 剧集列表 -> Hero smoothly
        remote.press(.up)
        usleep(600_000)
        XCTAssertFalse(isFocused(related0), "Expected UP from returned 关联条目 to move back to 剧集列表")
        remote.press(.up)
        usleep(800_000)
        XCTAssertTrue(isFocused(playButton), "Expected UP from 剧集列表 after pop return to reach Hero playButton")
    }

    @MainActor
    func testAnimeDetailCommentsSectionAndAllCommentsSheet() throws {
        let app = XCUIApplication()
        app.launch()

        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        let readyDeadline = Date().addingTimeInterval(40)
        while Date() < readyDeadline {
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        app.open(URL(string: "anitv://anime/7843")!)

        let playButton = app.buttons["detail_hero_play_button"].firstMatch
        let allBtn = app.buttons["detail_comments_all_button"].firstMatch
        let c0 = app.buttons["detail_comment_card_0"].firstMatch
        let c1 = app.buttons["detail_comment_card_1"].firstMatch
        let c2 = app.buttons["detail_comment_card_2"].firstMatch
        let c3 = app.buttons["detail_comment_card_3"].firstMatch

        XCTAssertTrue(playButton.waitForExistence(timeout: 20), "Expected Hero play button to appear")
        XCTAssertTrue(allBtn.waitForExistence(timeout: 20), "Expected All Comments square card to load")
        XCTAssertTrue(c0.exists && c1.exists && c2.exists, "Expected exactly 3 comment cards before All Comments card")
        XCTAssertFalse(c3.exists, "Expected at most 3 comment cards on the detail shelf")

        // Navigate downward to the 番剧吐槽 shelf
        let shelfTargets = [c0, c1, c2, allBtn]
        for _ in 0..<8 {
            if shelfTargets.contains(where: { isFocused($0) }) {
                break
            }
            remote.press(.down)
            usleep(550_000)
        }
        XCTAssertTrue(
            shelfTargets.contains(where: { isFocused($0) }),
            "Expected focus to reach 番剧吐槽 shelf"
        )
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_comments_1_shelf.png")
        )

        // Move right to All Comments card and open the Liquid Glass vertical sheet
        for _ in 0..<5 {
            if isFocused(allBtn) { break }
            remote.press(.right)
            usleep(260_000)
        }
        XCTAssertTrue(isFocused(allBtn), "Expected focus on 所有评论 square card")
        remote.press(.select)

        let sheet = app.descendants(matching: .any)["detail_all_comments_sheet"].firstMatch
        let row0 = app.descendants(matching: .any)["detail_all_comments_row_0"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 6), "Expected Liquid Glass All Comments sheet to appear")
        XCTAssertTrue(row0.waitForExistence(timeout: 6), "Expected first comment row inside sheet")
        XCTAssertFalse(app.buttons["写评价"].exists || app.staticTexts["写评价"].exists, "Expected no 写评价 button inside sheet")
        usleep(450_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_comments_2_sheet.png")
        )

        // Scroll vertically down inside All Comments sheet
        for _ in 0..<6 {
            remote.press(.down)
            usleep(260_000)
        }
        usleep(450_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_comments_3_sheet_scrolled.png")
        )

        // Dismiss via Menu and confirm focus returns to 所有评论 card
        remote.press(.menu)
        usleep(700_000)
        XCTAssertFalse(sheet.exists, "Expected Menu press to close All Comments sheet")
        XCTAssertTrue(isFocused(allBtn), "Expected focus to return to 所有评论 card after closing sheet")
    }

    @MainActor
    func testAnimeDetailHeavyLists25961Scrolling() throws {
        let app = XCUIApplication()
        app.launch()

        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        let readyDeadline = Date().addingTimeInterval(40)
        while Date() < readyDeadline {
            if app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        // Open anime 25961 (猫和老鼠（1965电视版）: 100 episodes + 190 related subjects)
        app.open(URL(string: "anitv://anime/25961")!)

        let playButton = app.buttons["detail_hero_play_button"].firstMatch
        let episodesReadyMarker = app.descendants(matching: .any)["detail_episodes_ready"].firstMatch
        let ep0 = app.buttons["detail_episode_card_0"].firstMatch
        let ep10 = app.buttons["detail_episode_card_10"].firstMatch
        let related0 = app.buttons["detail_related_card_0"].firstMatch

        XCTAssertTrue(playButton.waitForExistence(timeout: 20), "Expected Hero play button on 25961")
        XCTAssertTrue(episodesReadyMarker.waitForExistence(timeout: 20), "Expected episodes ready on 25961")
        XCTAssertTrue(ep0.waitForExistence(timeout: 10), "Expected episode 0 on 25961")
        XCTAssertTrue(related0.waitForExistence(timeout: 20), "Expected related subjects on 25961")

        usleep(800_000)
        XCTAssertTrue(isFocused(playButton), "Expected Hero play button to hold initial focus on 25961")

        // Down -> Episode 0
        remote.press(.down)
        usleep(750_000)
        XCTAssertTrue(isFocused(ep0), "Expected episode 0 card to gain focus on 25961")

        // Rapidly scroll right 10 times through LazyHStack episodes
        for _ in 0..<10 {
            remote.press(.right)
            usleep(220_000)
        }
        usleep(350_000)
        XCTAssertTrue(ep10.waitForExistence(timeout: 5), "Expected LazyHStack to materialize episode 10 card")
        XCTAssertTrue(isFocused(ep10), "Expected episode 10 card to hold focus after 10 right presses")

        // Single UP from scrolled episode must return directly to Hero playButton
        remote.press(.up)
        usleep(750_000)
        XCTAssertFalse(isFocused(ep10), "Expected UP from ep10 to leave episode list")
        XCTAssertTrue(isFocused(playButton), "Expected single UP from ep10 to return to Hero playButton")

        // Down back to episode list -> Down into 190-item 关联条目 -> scroll right 8 times
        remote.press(.down)
        usleep(750_000)
        XCTAssertTrue(isFocused(ep10), "Expected returning down to resume on ep10")
        remote.press(.down)
        usleep(600_000)
        for _ in 0..<8 {
            remote.press(.right)
            usleep(220_000)
        }
        usleep(500_000)
        XCTAssertFalse(isFocused(playButton), "Expected focus to remain in 关联条目 shelf")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_25961_related.png")
        )
    }

    @MainActor
    func testHomeHeroParallaxAndStageNavigation() throws {
        let app = XCUIApplication()
        app.launch()

        // Handle OOBE if simulator has no profile yet
        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.buttons["home_hero_play_button"].exists || app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists {
                break
            }
            usleep(300_000)
        }

        let playButton = app.buttons["home_hero_play_button"].firstMatch
        let continue0 = app.buttons["home_continue_card_0"].firstMatch
        let trending0 = app.buttons["home_trending_card_0"].firstMatch

        XCTAssertTrue(playButton.waitForExistence(timeout: 25), "Expected Home Hero play button to appear")
        let browseReadyDeadline = Date().addingTimeInterval(25)
        while Date() < browseReadyDeadline {
            if continue0.exists || trending0.exists {
                break
            }
            usleep(250_000)
        }
        let hasContinueWatching = continue0.exists
        let topCard = hasContinueWatching ? continue0 : trending0
        XCTAssertTrue(topCard.exists, "Expected at least one browse shelf card to load on Home")

        // Ensure Hero play button holds initial focus
        if !isFocused(playButton) {
            focusElement(playButton, direction: .down, maxSteps: 4)
        }
        usleep(900_000)
        XCTAssertTrue(isFocused(playButton), "Expected Home Hero play button to hold initial focus")
        let initialPlayLabel = playButton.label
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_home_1_hero.png")
        )

        // First Down -> Browse top (Hero backdrop bottom edge peeks just above indicator)
        remote.press(.down)
        usleep(900_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_home_2_browse_top.png")
        )
        XCTAssertFalse(isFocused(playButton), "Expected Hero play button to lose focus after moving down")
        XCTAssertTrue(isFocused(topCard), "Expected topmost browse card to gain focus on first Down")
        XCTAssertFalse(app.buttons["设置"].exists && app.buttons["设置"].isHittable, "Expected sidebar NOT to be revealed in browse stage")

        // Critical regression check: Pressing UP directly from Card #0 must return to Hero WITHOUT pulling out the sidebar
        remote.press(.up)
        usleep(950_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_home_3_back_to_hero.png")
        )
        XCTAssertFalse(app.buttons["设置"].exists && app.buttons["设置"].isHittable, "Expected UP from Card #0 NOT to pull out the sidebar")
        XCTAssertTrue(isFocused(playButton), "Expected UP from Card #0 to return focus to Hero play button")
        XCTAssertEqual(playButton.label, initialPlayLabel, "Expected returning to Hero not to accidentally switch carousel slides")

        // Down again, move right 3 times (if cards exist), and verify UP returns straight to Hero playButton without pulling out sidebar
        remote.press(.down)
        usleep(900_000)
        let card3 = app.buttons[hasContinueWatching ? "home_continue_card_3" : "home_trending_card_3"].firstMatch
        if card3.exists {
            for _ in 0..<3 {
                remote.press(.right)
                usleep(260_000)
            }
            usleep(350_000)
        }
        remote.press(.up)
        usleep(950_000)
        XCTAssertFalse(app.buttons["设置"].exists && app.buttons["设置"].isHittable, "Expected UP from scrolled shelf NOT to pull out the sidebar")
        XCTAssertTrue(isFocused(playButton), "Expected UP from topmost browse shelf to return focus to Hero play button")
        XCTAssertEqual(playButton.label, initialPlayLabel, "Expected returning to Hero from scrolled shelf not to accidentally switch carousel slides")

        // Down -> Browse top -> Down again to Trending (if Continue Watching exists) -> verify full dismissal & return
        remote.press(.down)
        usleep(900_000)

        if hasContinueWatching && trending0.exists {
            remote.press(.down)
            usleep(900_000)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_home_4_trending.png")
            )
            XCTAssertFalse(isFocused(playButton), "Expected focus to move down into Trending")

            remote.press(.up)
            usleep(900_000)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/anitv_home_5_back_to_continue.png")
            )
            XCTAssertFalse(isFocused(playButton), "Expected UP from Trending to land back on Continue Watching first")
        }

        // UP from Continue Watching / top row of Trending -> back to Hero play button
        remote.press(.up)
        usleep(900_000)
        XCTAssertTrue(isFocused(playButton), "Expected final UP to return focus cleanly to Hero play button")
    }

    @MainActor
    func testTimelineVerticalScrollDoesNotJumpFocus() throws {
        let app = XCUIApplication()
        app.launch()

        // Pass OOBE if simulator has no profile yet
        let oobeDeadline = Date().addingTimeInterval(35)
        while Date() < oobeDeadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.buttons["home_hero_play_button"].exists || app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists {
                break
            }
            usleep(300_000)
        }

        let readyDeadline = Date().addingTimeInterval(30)
        while Date() < readyDeadline {
            if app.buttons["home_hero_play_button"].exists || app.staticTexts["热门条目"].exists || app.staticTexts["继续观看"].exists {
                break
            }
            usleep(300_000)
        }

        revealSidebar(in: app)
        usleep(400_000)

        let profileTarget = findSidebarProfileTarget(in: app)
        XCTAssertTrue(profileTarget.waitForExistence(timeout: 5), "Expected sidebar_profile_button to exist")
        focusElement(profileTarget, direction: .up, maxSteps: 10)
        XCTAssertTrue(isFocused(profileTarget), "Expected focus anchored on sidebar_profile_button")

        // Sidebar order from profile header: 搜索 (1), 首页 (2), 排行榜 (3), 收藏 (4), 时间线 (5)
        for _ in 0..<5 {
            remote.press(.down)
            usleep(220_000)
        }
        remote.press(.select)
        usleep(500_000)
        remote.press(.right)

        func focusedTimelineCard() -> (dayKey: String, index: Int)? {
            let focused = app.buttons
                .matching(NSPredicate(format: "identifier BEGINSWITH 'timeline_card_' AND hasFocus == true"))
                .firstMatch
            guard focused.exists else { return nil }
            let parts = focused.identifier.components(separatedBy: "_")
            guard parts.count >= 4, let idx = Int(parts.last!) else { return nil }
            let dayKey = parts[2..<(parts.count - 1)].joined(separator: "_")
            return (dayKey, idx)
        }

        let cardDeadline = Date().addingTimeInterval(25)
        var startCard: (dayKey: String, index: Int)?
        while Date() < cardDeadline {
            if let card = focusedTimelineCard() {
                startCard = card
                break
            }
            if app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'timeline_card_'")).firstMatch.exists {
                remote.press(.right)
            }
            usleep(350_000)
        }
        guard let initial = startCard else {
            XCTFail("Expected a timeline_card_ button to gain focus")
            return
        }

        // Wait for single-shot initial focus redirect to settle on the 2nd visible column (latest aired episode)
        usleep(500_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_timeline_initial.png")
        )
        let focusedInitial = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'timeline_card_' AND hasFocus == true"))
            .firstMatch
        XCTAssertTrue(focusedInitial.exists, "Expected a timeline card to remain focused after initial redirect")
        XCTAssertGreaterThan(
            focusedInitial.frame.minX,
            400,
            "Expected initial Timeline focus to land in the 2nd visible column (latest aired episode), not leftmost column; frame=\(focusedInitial.frame)"
        )
        let settledInitial = focusedTimelineCard() ?? initial

        // Rapidly press Down 4 times (faster than the old 0.22s scrollTo animation)
        for _ in 0..<4 {
            remote.press(.down)
            usleep(180_000)
        }
        usleep(350_000)
        guard let afterDown = focusedTimelineCard() else {
            XCTFail("Expected focus to remain on a timeline card after rapid Down presses")
            return
        }
        XCTAssertEqual(afterDown.dayKey, settledInitial.dayKey, "Expected rapid Down presses to stay in the same day column")
        XCTAssertGreaterThanOrEqual(afterDown.index, settledInitial.index, "Expected Down presses not to jump backward")

        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_timeline_verify.png")
        )

        // Step Up 1-by-1 and verify no cross-column jump or skipping
        var prevIndex = afterDown.index
        for step in 1...4 {
            remote.press(.up)
            usleep(220_000)
            guard let current = focusedTimelineCard() else {
                XCTFail("Expected focus to remain on a timeline card on Up step \(step)")
                return
            }
            XCTAssertEqual(current.dayKey, settledInitial.dayKey, "Expected Up step \(step) to stay in day column \(settledInitial.dayKey), got \(current.dayKey)")
            XCTAssertLessThanOrEqual(current.index, prevIndex, "Expected Up step \(step) not to jump downward")
            XCTAssertLessThanOrEqual(prevIndex - current.index, 1, "Expected Up step \(step) not to skip cards (from \(prevIndex) to \(current.index))")
            prevIndex = current.index
        }

        // Scroll horizontally right across 3 day columns and verify the entire card (not just poster) is fully onscreen
        for _ in 0..<3 {
            remote.press(.right)
            usleep(350_000)
        }
        usleep(350_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_timeline_right_verify.png")
        )
        let focusedRight = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'timeline_card_' AND hasFocus == true"))
            .firstMatch
        XCTAssertTrue(focusedRight.exists, "Expected a timeline card to remain focused after scrolling right")
        XCTAssertGreaterThanOrEqual(focusedRight.frame.width, 400, "Expected full-width card to own focus")
        XCTAssertLessThanOrEqual(focusedRight.frame.maxX, 1922, "Expected entire focused card to scroll onto screen without clipping right edge; frame=\(focusedRight.frame)")
    }

    // MARK: - Navigation Helpers

    @MainActor
    private func findSidebarProfileTarget(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons["sidebar_profile_button"].firstMatch
        if button.exists {
            return button
        }
        let cell = app.cells.containing(.any, identifier: "sidebar_profile_button").firstMatch
        if cell.exists {
            return cell
        }
        return app.descendants(matching: .any)["sidebar_profile_button"].firstMatch
    }

    @MainActor
    private func revealSidebar(in app: XCUIApplication) {
        if app.buttons["设置"].exists && app.buttons["设置"].isHittable {
            return
        }
        let homePill = app.buttons["首页"].firstMatch
        if homePill.exists && homePill.isHittable {
            focusElement(homePill, direction: .up, maxSteps: 5)
            if isFocused(homePill) {
                remote.press(.select)
                usleep(400_000)
            }
        }
        if !app.buttons["设置"].exists || !app.buttons["设置"].isHittable {
            for _ in 0..<4 {
                remote.press(.left)
                usleep(350_000)
                if app.buttons["设置"].exists && app.buttons["设置"].isHittable {
                    break
                }
            }
        }
        if !app.buttons["设置"].exists || !app.buttons["设置"].isHittable {
            remote.press(.menu)
            usleep(400_000)
        }
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 8), "Expected Sidebar 设置 item to be visible")
    }

    @MainActor
    private func launchAppAndReachSettings() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()

        // Handle OOBE if simulator has no profile yet
        let deadline = Date().addingTimeInterval(35)
        while Date() < deadline {
            if app.buttons["作为游客继续"].exists {
                let guestBtn = app.buttons["作为游客继续"]
                focusElement(guestBtn, direction: .down, maxSteps: 4)
                remote.press(.select)
                break
            }
            if app.buttons["settings_subpage_个人资料"].exists || app.staticTexts["继续观看"].exists || app.buttons["首页"].exists {
                break
            }
            usleep(300_000)
        }

        // Wait until Home or Sidebar is ready
        let readyDeadline = Date().addingTimeInterval(40)
        while Date() < readyDeadline {
            if app.buttons["首页"].exists || app.staticTexts["继续观看"].exists || app.buttons["设置"].exists {
                break
            }
            usleep(300_000)
        }

        // Open Sidebar if not open
        if !app.buttons["设置"].exists || !app.buttons["设置"].isHittable {
            let homePill = app.buttons["首页"].firstMatch
            if homePill.exists && homePill.isHittable {
                focusElement(homePill, direction: .up, maxSteps: 5)
                if isFocused(homePill) {
                    remote.press(.select)
                    usleep(400_000)
                }
            }
            if !app.buttons["设置"].exists || !app.buttons["设置"].isHittable {
                for _ in 0..<4 {
                    remote.press(.left)
                    usleep(350_000)
                    if app.buttons["设置"].exists && app.buttons["设置"].isHittable {
                        break
                    }
                }
            }
            if !app.buttons["设置"].exists || !app.buttons["设置"].isHittable {
                remote.press(.menu)
                usleep(400_000)
            }
        }

        let settingsSidebarBtn = app.buttons["设置"]
        XCTAssertTrue(settingsSidebarBtn.waitForExistence(timeout: 8), "Expected Sidebar 设置 item to be visible")
        focusElement(settingsSidebarBtn, direction: .down, maxSteps: 8)
        remote.press(.select)
        usleep(300_000)
        remote.press(.right)
        usleep(300_000)
        return app
    }

    @MainActor
    private func isFocused(_ element: XCUIElement) -> Bool {
        if element.hasFocus { return true }
        if (element.value as? String) == "focused" { return true }
        return element.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).count > 0
    }

    @MainActor
    private func focusElementIfNeeded(
        _ element: XCUIElement,
        direction: XCUIRemote.Button,
        maxSteps: Int
    ) {
        usleep(180_000)
        focusElement(element, direction: direction, maxSteps: maxSteps)
    }

    @MainActor
    private func focusElement(
        _ element: XCUIElement,
        direction: XCUIRemote.Button,
        maxSteps: Int
    ) {
        if isFocused(element) { return }
        for _ in 0..<maxSteps {
            remote.press(direction)
            usleep(180_000)
            if isFocused(element) { return }
        }
    }

    @MainActor
    private func menuOptionCell(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'settings_dropdown_option_' AND label == %@", title)
        ).firstMatch
    }

    @MainActor
    private func isMenuOptionFocused(_ title: String, in app: XCUIApplication) -> Bool {
        isFocused(menuOptionCell(title, in: app))
    }

    @MainActor
    private func focusAndSelectMenuOption(_ title: String, in app: XCUIApplication) {
        if !isMenuOptionFocused(title, in: app) {
            for _ in 0..<6 {
                remote.press(.down)
                usleep(150_000)
                if isMenuOptionFocused(title, in: app) { break }
            }
        }
        if !isMenuOptionFocused(title, in: app) {
            for _ in 0..<6 {
                remote.press(.up)
                usleep(150_000)
                if isMenuOptionFocused(title, in: app) { break }
            }
        }
        XCTAssertTrue(isMenuOptionFocused(title, in: app), "Expected dropdown option '\(title)' to be focused")
        remote.press(.select)
        usleep(250_000)
    }

    @MainActor
    private func enterTextInTVOSField(_ rowButton: XCUIElement, text: String, in app: XCUIApplication) {
        XCTAssertTrue(isFocused(rowButton) || rowButton.exists)
        remote.press(.select)

        let activeTextField = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        let activeSecureField = app.secureTextFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        let anyKey = app.keys.firstMatch
        let keyboardDeadline = Date().addingTimeInterval(4)
        var targetField: XCUIElement?
        while Date() < keyboardDeadline {
            if activeTextField.exists {
                targetField = activeTextField
                break
            }
            if activeSecureField.exists {
                targetField = activeSecureField
                break
            }
            if anyKey.exists {
                let fallbackField = app.textFields.firstMatch
                if fallbackField.exists {
                    targetField = fallbackField
                    break
                }
                let fallbackSecure = app.secureTextFields.firstMatch
                if fallbackSecure.exists {
                    targetField = fallbackSecure
                    break
                }
            }
            usleep(120_000)
        }
        guard let field = targetField else {
            XCTFail("Expected pressing input row to directly open tvOS full-screen keyboard without alert")
            return
        }
        XCTAssertFalse(app.alerts.firstMatch.exists, "Expected direct keyboard launch with no intermediate alert dialog")

        field.typeText(text)
        usleep(300_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
            to: URL(fileURLWithPath: "/tmp/anitv_ui_direct_keyboard.png")
        )

        let doneButton = app.buttons["Done"].firstMatch
        let chineseDoneButton = app.buttons["完成"].firstMatch
        if doneButton.exists {
            focusElement(doneButton, direction: .down, maxSteps: 6)
            if !isFocused(doneButton) {
                focusElement(doneButton, direction: .right, maxSteps: 6)
            }
            if isFocused(doneButton) {
                remote.press(.select)
            } else {
                field.typeText("\n")
            }
        } else if chineseDoneButton.exists {
            focusElement(chineseDoneButton, direction: .down, maxSteps: 6)
            if !isFocused(chineseDoneButton) {
                focusElement(chineseDoneButton, direction: .right, maxSteps: 6)
            }
            if isFocused(chineseDoneButton) {
                remote.press(.select)
            } else {
                field.typeText("\n")
            }
        } else {
            field.typeText("\n")
        }

        usleep(450_000)
        XCTAssertTrue(rowButton.waitForExistence(timeout: 4))
        XCTAssertTrue(isFocused(rowButton), "Expected focus to return to input row after dismissing keyboard")
    }

    @MainActor
    private func isButtonLabelFocused(_ label: String, in app: XCUIApplication) -> Bool {
        app.buttons.matching(NSPredicate(format: "label == %@ AND hasFocus == true", label)).count > 0
    }

    @MainActor
    private func focusAlertConfirmButton(titled label: String, in app: XCUIApplication) {
        if isButtonLabelFocused(label, in: app) { return }
        for direction in [XCUIRemote.Button.down, .down, .right, .left, .left, .up] {
            remote.press(direction)
            usleep(180_000)
            if isButtonLabelFocused(label, in: app) { return }
        }
    }

    @MainActor
    private func selectDialogButton(titled label: String, in app: XCUIApplication) {
        focusAlertConfirmButton(titled: label, in: app)
        if !isButtonLabelFocused(label, in: app) {
            for direction in [XCUIRemote.Button.up, .up, .down, .down] {
                remote.press(direction)
                usleep(180_000)
                if isButtonLabelFocused(label, in: app) { break }
            }
        }
        XCTAssertTrue(isButtonLabelFocused(label, in: app), "Expected dialog button '\(label)' to be focused")
        remote.press(.select)
        usleep(300_000)
    }
}
