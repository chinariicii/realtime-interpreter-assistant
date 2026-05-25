import SwiftUI
import AppKit
@preconcurrency import Translation
#if canImport(OfflineInterpreterKit)
import OfflineInterpreterKit
#endif

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("windowPinned") private var keepWindowPinned = false
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var activePreparationID: UUID?
    @State private var isHoveringControls = false
    @State private var windowChromeRefreshToken = 0

    var body: some View {
        GeometryReader { geometry in
            let contentScale = windowScale(for: geometry.size)
            let toolbarScale = toolbarScale(for: geometry.size)

            VStack(spacing: scaled(10, by: contentScale)) {
                if shouldShowExpandedControls {
                    controls(scale: toolbarScale)
                        .onHover { hovering in
                            withAnimation(.easeInOut(duration: 0.12)) {
                                isHoveringControls = hovering
                            }
                        }
                } else {
                    collapsedControls(scale: toolbarScale)
                        .onHover { hovering in
                            withAnimation(.easeInOut(duration: 0.12)) {
                                isHoveringControls = hovering
                            }
                        }
                }
                if let preparationStatusText = viewModel.preparationStatusText {
                    translationPreparationBanner(text: preparationStatusText, scale: contentScale)
                }
                subtitles
                footer(scale: contentScale)
            }
            .padding(scaled(12, by: contentScale))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(windowBackground)
        }
        .frame(minWidth: 920, minHeight: 300)
        .background(windowBackground)
        .ignoresSafeArea(viewModel.hideWindowTitleBar ? .container : [], edges: .top)
        .background(WindowAccessor(
            viewModel: viewModel,
            keepWindowPinned: $keepWindowPinned,
            isPinned: keepWindowPinned,
            hidesTitleBar: viewModel.hideWindowTitleBar,
            backgroundColor: nsWindowBackgroundColor,
            backgroundOpacity: viewModel.windowBackgroundOpacity,
            refreshToken: windowChromeRefreshToken
        ))
        .onChange(of: viewModel.displayMode) { _, _ in
            windowChromeRefreshToken &+= 1
        }
        .onChange(of: viewModel.hideWindowTitleBar) { _, _ in
            windowChromeRefreshToken &+= 1
        }
        .onChange(of: viewModel.translationPreparationRequest?.id) { _, _ in
            guard let request = viewModel.translationPreparationRequest else {
                translationConfiguration = nil
                activePreparationID = nil
                return
            }

            activePreparationID = request.id
            translationConfiguration = TranslationSession.Configuration(
                source: request.pair.source.localeLanguage,
                target: request.pair.target.localeLanguage
            )
        }
        .translationTask(translationConfiguration) { session in
            let requestID = activePreparationID
            do {
                try await prepareTranslation(session)
                await MainActor.run {
                    guard requestID == activePreparationID else { return }
                    translationConfiguration = nil
                    activePreparationID = nil
                    viewModel.completeTranslationPreparation()
                }
            } catch {
                await MainActor.run {
                    guard requestID == activePreparationID else { return }
                    translationConfiguration = nil
                    activePreparationID = nil
                    viewModel.failTranslationPreparation(error)
                }
            }
        }
        .alert("运行错误", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { newValue in
                if !newValue {
                    viewModel.dismissError()
                }
            }
        )) {
            Button("继续翻译", role: .cancel) {
                viewModel.dismissError()
            }
        } message: {
            Text(viewModel.errorMessage ?? "未知错误")
        }
    }

    private var shouldShowExpandedControls: Bool {
        !viewModel.autoHideControls || !viewModel.isRunning || isHoveringControls
    }

    private func prepareTranslation(_ session: TranslationSession) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await session.prepareTranslation()
            }

            group.addTask {
                try await Task.sleep(for: .seconds(45))
                throw TranslationPreparationTimeoutError()
            }

            _ = try await group.next()
            group.cancelAll()
        }
    }

    @ViewBuilder
    private func controls(scale: CGFloat) -> some View {
        if viewModel.hideWindowTitleBar {
            hiddenTitleBarControls(scale: scale)
        } else {
            standardTitleBarControls(scale: scale)
        }
    }

    private func standardTitleBarControls(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(10, by: scale)) {
            ScrollView(.horizontal, showsIndicators: false) {
                controlToolbarPrimaryItems(scale: scale)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .layoutPriority(1)

            controlToolbarSecondaryItems(scale: scale)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .controlSize(scale < 0.84 ? .small : .regular)
        .padding(.horizontal, scaled(14, by: scale))
        .padding(.vertical, scaled(9, by: scale))
        .background(sectionBackground(cornerRadius: 14))
    }

    private func hiddenTitleBarControls(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(8, by: scale)) {
            hiddenTitleBarPrimaryItems(scale: scale)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(3)

            Spacer(minLength: scaled(12, by: scale))

            hiddenTitleBarLanguagePair(scale: scale)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(4)

            Spacer(minLength: scaled(12, by: scale))

            controlToolbarSecondaryItems(scale: scale, compact: true)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)

            controlToolbarWindowActions(scale: scale, compact: true)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .controlSize(.small)
        .padding(.horizontal, scaled(10, by: scale))
        .padding(.vertical, scaled(8, by: scale))
        .background(sectionBackground(cornerRadius: 14))
    }

    private func controlToolbarPrimaryItems(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(12, by: scale)) {
            titleBarModeButton(scale: scale)
                .fixedSize(horizontal: true, vertical: false)

            Divider()
                .frame(height: scaled(24, by: scale))

            inlineToolbarField(title: "音频", scale: scale) {
                Picker("", selection: $viewModel.audioSource) {
                    Text("系统音频").tag(AudioSourceKind.systemAudio)
                    Text("麦克风").tag(AudioSourceKind.microphone)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: max(148, 210 * scale))
                .onChange(of: viewModel.audioSource) { _, _ in
                    viewModel.handleAudioSourceChanged()
                }
            }

            inlineToolbarField(title: "源", scale: scale) {
                compactMenuPicker(
                    selection: Binding(
                        get: { viewModel.selectedSourceLanguage },
                        set: { viewModel.configureSourceLanguage($0) }
                    ),
                    width: languagePickerWidth(scale: scale)
                )
            }

            Button {
                viewModel.swapLanguageDirection()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: max(12, 12 * scale), weight: .semibold))
                    .frame(width: max(26, 28 * scale), height: max(22, 24 * scale))
            }
            .buttonStyle(.bordered)
            .help("互换源语言和目标语言")
            .accessibilityLabel("互换源语言和目标语言")
            .keyboardShortcut("r", modifiers: [.command])

            inlineToolbarField(title: "目标", scale: scale) {
                compactMenuPicker(
                    selection: Binding(
                        get: { viewModel.targetLanguage },
                        set: { viewModel.configureTargetLanguage($0) }
                    ),
                    disabledLanguage: viewModel.selectedSourceLanguage,
                    width: languagePickerWidth(scale: scale)
                )
            }
        }
    }

    private func languagePickerWidth(scale: CGFloat) -> CGFloat {
        max(126, 128 * scale)
    }

    private func hiddenTitleBarPrimaryItems(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(7, by: scale)) {
            titleBarModeButton(scale: scale)
                .fixedSize(horizontal: true, vertical: false)

            Divider()
                .frame(height: scaled(22, by: scale))

            compactAudioSourceMenu(scale: scale)
        }
    }

    private func compactAudioSourceMenu(scale: CGFloat) -> some View {
        Picker("", selection: $viewModel.audioSource) {
            Text("系统音频").tag(AudioSourceKind.systemAudio)
            Text("麦克风").tag(AudioSourceKind.microphone)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: max(92, 100 * scale))
        .onChange(of: viewModel.audioSource) { _, _ in
            viewModel.handleAudioSourceChanged()
        }
        .help("音频输入")
    }

    private func hiddenTitleBarLanguagePair(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(4, by: scale)) {
            hiddenLanguageField(
                title: "源",
                selection: Binding(
                    get: { viewModel.selectedSourceLanguage },
                    set: { viewModel.configureSourceLanguage($0) }
                ),
                scale: scale
            )

            Button {
                viewModel.swapLanguageDirection()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: max(11, 11 * scale), weight: .semibold))
                    .frame(width: max(24, 26 * scale), height: max(21, 23 * scale))
            }
            .buttonStyle(.bordered)
            .help("互换源语言和目标语言")
            .accessibilityLabel("互换源语言和目标语言")
            .keyboardShortcut("r", modifiers: [.command])

            hiddenLanguageField(
                title: "目标",
                selection: Binding(
                    get: { viewModel.targetLanguage },
                    set: { viewModel.configureTargetLanguage($0) }
                ),
                disabledLanguage: viewModel.selectedSourceLanguage,
                scale: scale
            )
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func hiddenLanguageField(
        title: String,
        selection: Binding<SupportedLanguage>,
        disabledLanguage: SupportedLanguage? = nil,
        scale: CGFloat
    ) -> some View {
        HStack(alignment: .center, spacing: scaled(2, by: scale)) {
            Text(title)
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)

            hiddenLanguageMenu(
                selection: selection,
                disabledLanguage: disabledLanguage,
                scale: scale
            )
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func hiddenLanguageMenu(
        selection: Binding<SupportedLanguage>,
        disabledLanguage: SupportedLanguage? = nil,
        scale: CGFloat
    ) -> some View {
        Menu {
            ForEach(SupportedLanguage.allCases) { language in
                Button(language.displayName) {
                    selection.wrappedValue = language
                }
                .disabled(language == disabledLanguage)
            }
        } label: {
            HStack(alignment: .center, spacing: scaled(4, by: scale)) {
                Text(selection.wrappedValue.displayName)
                    .lineLimit(1)
                    .minimumScaleFactor(0.92)
                    .font(.system(size: max(12, 12 * scale), weight: .semibold))

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: max(9, 9 * scale), weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .frame(
                width: hiddenLanguagePickerWidth(for: selection.wrappedValue, scale: scale),
                height: max(24, 26 * scale),
                alignment: .center
            )
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func hiddenLanguagePickerWidth(for language: SupportedLanguage, scale: CGFloat) -> CGFloat {
        let textWidth = CGFloat(language.displayName.count) * max(12, 12 * scale)
        let chromeWidth = max(34, 36 * scale)
        return min(max(74, textWidth + chromeWidth), max(86, 90 * scale))
    }

    private func controlToolbarSecondaryItems(scale: CGFloat, compact: Bool = false) -> some View {
        HStack(alignment: .center, spacing: scaled(compact ? 7 : 10, by: scale)) {
            subtitleStyleMenu(scale: scale)
            advancedControlsMenu(scale: scale)
        }
    }

    private func controlToolbarWindowActions(scale: CGFloat, compact: Bool = false) -> some View {
        HStack(alignment: .center, spacing: scaled(compact ? 7 : 10, by: scale)) {
            Divider()
                .frame(height: scaled(24, by: scale))

            Button(compact ? (keepWindowPinned ? "取消" : "置顶") : (keepWindowPinned ? "取消置顶" : "置顶")) {
                keepWindowPinned.toggle()
            }
            .buttonStyle(.bordered)
            .frame(minWidth: compact ? 44 : nil)
            .tint(keepWindowPinned ? .accentColor : nil)
            .help(keepWindowPinned ? "取消窗口置顶" : "窗口置顶")

            Button("清空") {
                viewModel.clearSubtitles()
            }
            .buttonStyle(.bordered)
            .frame(minWidth: compact ? 44 : nil)
            .keyboardShortcut("k", modifiers: [.command])

            transcriptExportMenu()
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .frame(minWidth: compact ? 48 : nil)

            Button(viewModel.startButtonTitle) {
                viewModel.startOrStop()
            }
            .font(.system(size: max(13, 13 * scale), weight: .bold))
            .frame(
                minWidth: max(compact ? 66 : 54, 62 * scale),
                minHeight: max(compact ? 30 : 27, 30 * scale)
            )
            .controlSize(.regular)
            .buttonStyle(.borderedProminent)
            .tint(viewModel.isRunning ? .red : .gray)
            .disabled(!viewModel.canTriggerPrimaryAction)
            .keyboardShortcut(.space, modifiers: [.command])
        }
    }

    private func collapsedControls(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(10, by: scale)) {
            titleBarModeButton(scale: scale)

            Divider()
                .frame(height: scaled(22, by: scale))

            Text(viewModel.languageDirectionText)
                .font(.system(size: max(12, 12 * scale), weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)

            Text("输入：\(viewModel.audioSourceDisplayName)")
                .font(.system(size: max(11, 11 * scale), weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)

            Spacer(minLength: 0)

            Text("移入显示控制栏")
                .font(.system(size: max(11, 11 * scale)))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            if viewModel.hideWindowTitleBar {
                controlToolbarWindowActions(scale: scale, compact: true)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .controlSize(scale < 0.84 ? .small : .regular)
        .padding(.horizontal, scaled(14, by: scale))
        .padding(.vertical, scaled(7, by: scale))
        .background(sectionBackground(cornerRadius: 14))
    }

    private func titleBarModeButton(scale: CGFloat) -> some View {
        Button {
            viewModel.configureHideWindowTitleBar(!viewModel.hideWindowTitleBar)
        } label: {
            Image(systemName: viewModel.hideWindowTitleBar ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                .font(.system(size: max(14, 15 * scale), weight: .semibold))
                .frame(width: max(28, 32 * scale), height: max(24, 28 * scale))
        }
        .buttonStyle(.borderless)
        .help(viewModel.hideWindowTitleBar ? "恢复标题栏" : "隐藏标题栏")
        .accessibilityLabel(viewModel.hideWindowTitleBar ? "恢复标题栏" : "隐藏标题栏")
    }

    private func inlineToolbarField<Content: View>(
        title: String,
        scale: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: scaled(6, by: scale)) {
            Text(title)
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
            content()
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func compactMenuPicker(
        selection: Binding<SupportedLanguage>,
        disabledLanguage: SupportedLanguage? = nil,
        width: CGFloat
    ) -> some View {
        Picker("", selection: selection) {
            ForEach(SupportedLanguage.allCases) { language in
                Text(language.displayName)
                    .tag(language)
                    .disabled(language == disabledLanguage)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize(horizontal: true, vertical: false)
        .frame(width: width, alignment: .leading)
    }

    private func compactColorPicker(
        selection: Binding<SubtitleColorStyle>,
        width: CGFloat
    ) -> some View {
        Picker("", selection: selection) {
            ForEach(SubtitleColorStyle.allCases) { style in
                Text(style.displayName).tag(style)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: width)
    }

    private func compactDisplayModePicker(width: CGFloat) -> some View {
        Picker("", selection: Binding(
            get: { viewModel.displayMode },
            set: { viewModel.configureDisplayMode($0) }
        )) {
            ForEach(TranscriptDisplayMode.allCases) { mode in
                Text(mode.displayName).tag(mode)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: width)
    }

    private func advancedControlsMenu(scale: CGFloat) -> some View {
        Menu {
            Picker("显示模式", selection: Binding(
                get: { viewModel.displayMode },
                set: { viewModel.configureDisplayMode($0) }
            )) {
                ForEach(TranscriptDisplayMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Toggle("朗读译文", isOn: Binding(
                get: { viewModel.speakTranslations },
                set: { viewModel.configureSpeakTranslations($0) }
            ))

            Toggle("控制栏自动隐藏", isOn: Binding(
                get: { viewModel.autoHideControls },
                set: { viewModel.configureAutoHideControls($0) }
            ))

            Toggle("隐藏标题栏", isOn: Binding(
                get: { viewModel.hideWindowTitleBar },
                set: { viewModel.configureHideWindowTitleBar($0) }
            ))

            Divider()

            Picker("背景颜色", selection: Binding(
                get: { viewModel.windowBackgroundStyle },
                set: { viewModel.configureWindowBackgroundStyle($0) }
            )) {
                ForEach(WindowBackgroundStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }

            Picker("背景不透明度", selection: Binding(
                get: { viewModel.windowBackgroundOpacity },
                set: { viewModel.configureWindowBackgroundOpacity($0) }
            )) {
                ForEach(backgroundOpacityOptions, id: \.self) { opacity in
                    Text("\(Int((opacity * 100).rounded()))%").tag(opacity)
                }
            }
        } label: {
            Label("更多", systemImage: "ellipsis.circle")
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
        }
        .help("显示、朗读、自动隐藏、标题栏和背景")
    }

    private func windowAppearanceMenu(scale: CGFloat) -> some View {
        Menu {
            Toggle("控制栏自动隐藏", isOn: Binding(
                get: { viewModel.autoHideControls },
                set: { viewModel.configureAutoHideControls($0) }
            ))

            Toggle("隐藏标题栏", isOn: Binding(
                get: { viewModel.hideWindowTitleBar },
                set: { viewModel.configureHideWindowTitleBar($0) }
            ))

            Divider()

            Picker("背景颜色", selection: Binding(
                get: { viewModel.windowBackgroundStyle },
                set: { viewModel.configureWindowBackgroundStyle($0) }
            )) {
                ForEach(WindowBackgroundStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }

            Picker("背景不透明度", selection: Binding(
                get: { viewModel.windowBackgroundOpacity },
                set: { viewModel.configureWindowBackgroundOpacity($0) }
            )) {
                ForEach(backgroundOpacityOptions, id: \.self) { opacity in
                    Text("\(Int((opacity * 100).rounded()))%").tag(opacity)
                }
            }
        } label: {
            Label("背景", systemImage: "macwindow")
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
        }
        .help("标题栏、控制栏折叠和背景透明度")
    }

    private func subtitleStyleMenu(scale: CGFloat) -> some View {
        Menu {
            Picker("原文颜色", selection: $viewModel.sourceSubtitleColorStyle) {
                ForEach(SubtitleColorStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }

            Picker("译文颜色", selection: $viewModel.translationSubtitleColorStyle) {
                ForEach(SubtitleColorStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }

            Divider()

            fontSizeButtons(title: "原文字号", selection: $viewModel.sourceFontSize, range: 14...34)
            fontSizeButtons(title: "译文字号", selection: $viewModel.translationFontSize, range: 18...42)

            Divider()

            Text("透明度 \(Int((viewModel.subtitleOpacity * 100).rounded()))%")

            Button("透明度 +10%") {
                viewModel.configureSubtitleOpacity(viewModel.subtitleOpacity + 0.1)
            }
            .disabled(viewModel.subtitleOpacity >= 1)

            Button("透明度 -10%") {
                viewModel.configureSubtitleOpacity(viewModel.subtitleOpacity - 0.1)
            }
            .disabled(viewModel.subtitleOpacity <= 0.35)

            Button("恢复不透明") {
                viewModel.configureSubtitleOpacity(1)
            }
        } label: {
            Label("字幕", systemImage: "textformat.size")
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
        }
        .help("字幕颜色、字号和透明度")
    }

    @ViewBuilder
    private func fontSizeButtons(
        title: String,
        selection: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        Button("\(title) -") {
            selection.wrappedValue = max(range.lowerBound, selection.wrappedValue - 1)
        }
        .disabled(selection.wrappedValue <= range.lowerBound)

        Button("\(title) +") {
            selection.wrappedValue = min(range.upperBound, selection.wrappedValue + 1)
        }
        .disabled(selection.wrappedValue >= range.upperBound)
    }

    private func inlineFontSizeControl(
        title: String,
        selection: Binding<Double>,
        range: ClosedRange<Double>,
        width: CGFloat
    ) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("-") {
                    selection.wrappedValue = max(range.lowerBound, selection.wrappedValue - 1)
                }
                .buttonStyle(.bordered)
                .disabled(selection.wrappedValue <= range.lowerBound)

                Button("+") {
                    selection.wrappedValue = min(range.upperBound, selection.wrappedValue + 1)
                }
                .buttonStyle(.bordered)
                .disabled(selection.wrappedValue >= range.upperBound)
            }
            .frame(width: width, alignment: .leading)
        }
    }

    private func opacityControl(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(6, by: scale)) {
            Text("透明度")
                .font(.system(size: max(11, 11 * scale), weight: .semibold))
                .foregroundStyle(.secondary)

            Slider(
                value: Binding(
                    get: { viewModel.subtitleOpacity },
                    set: { viewModel.configureSubtitleOpacity($0) }
                ),
                in: 0.35...1
            )
            .frame(width: max(78, 96 * scale))

            Text("\(Int((viewModel.subtitleOpacity * 100).rounded()))%")
                .font(.system(size: max(10, 10 * scale), weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: max(32, 34 * scale), alignment: .trailing)
        }
    }

    private func transcriptExportMenu() -> some View {
        Menu("导出") {
            Button("导出 Word (.docx)") {
                viewModel.exportTranscript(as: .word)
            }
            Button("导出 TXT (.txt)") {
                viewModel.exportTranscript(as: .txt)
            }
            Button("导出 Markdown (.md)") {
                viewModel.exportTranscript(as: .markdown)
            }
        }
    }

    private var backgroundOpacityOptions: [Double] {
        [1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3]
    }

    @ViewBuilder
    private var subtitles: some View {
        switch viewModel.displayMode {
        case .splitColumns:
            HSplitView {
                transcriptPane(
                    title: "原文（\(viewModel.selectedSourceLanguage.displayName)）",
                    segments: viewModel.displayedSegments,
                    placeholder: "Waiting for audio...",
                    text: \.sourceText,
                    fontSize: viewModel.sourceFontSize,
                    color: sourceColor
                )
                .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)

                transcriptPane(
                    title: "译文（\(viewModel.targetLanguage.displayName)）",
                    segments: viewModel.displayedSegments,
                    placeholder: "等待翻译...",
                    text: \.translatedText,
                    fontSize: viewModel.translationFontSize,
                    color: translationColor
                )
                .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .bilingualTimeline:
            bilingualTimelinePane(
                title: "\(viewModel.selectedSourceLanguage.displayName) -> \(viewModel.targetLanguage.displayName)",
                segments: viewModel.displayedSegments
            )

        case .translationOnly:
            transcriptPane(
                title: "译文（\(viewModel.targetLanguage.displayName)）",
                segments: viewModel.displayedSegments,
                placeholder: "等待翻译...",
                text: \.translatedText,
                fontSize: viewModel.translationFontSize,
                color: translationColor
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func translationPreparationBanner(text: String, scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: scaled(10, by: scale)) {
            ProgressView()
                .controlSize(scale < 0.84 ? .small : .regular)

            VStack(alignment: .leading, spacing: 4) {
                Text("正在准备语言资源")
                    .font(.system(size: 12, weight: .semibold))
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text("当前阶段只显示系统准备状态，macOS 不会提供下载百分比。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, scaled(14, by: scale))
        .padding(.vertical, scaled(10, by: scale))
        .background(sectionBackground(cornerRadius: 14))
    }

    private func transcriptPane(
        title: String,
        segments: [TranslationSegment],
        placeholder: String,
        text: KeyPath<TranslationSegment, String>,
        fontSize: Double,
        color: Color
    ) -> some View {
        GeometryReader { geometry in
            let effectiveFontSize = adaptiveFontSize(base: fontSize, containerSize: geometry.size)
            let contentSignature = transcriptSignature(for: segments, text: text)

            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                ScrollViewReader { proxy in
                    let bottomAnchorID = "bottom-anchor"
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if segments.isEmpty {
                                Text(placeholder)
                                    .font(.system(size: effectiveFontSize, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(width: max(geometry.size.width - 16, 0), alignment: .leading)
                            } else {
                                ForEach(segments) { segment in
                                    Text(segment[keyPath: text])
                                        .font(.system(size: effectiveFontSize, weight: .semibold, design: .default))
                                        .foregroundStyle(color)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(nil)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(width: max(geometry.size.width - 16, 0), alignment: .leading)
                                        .textSelection(.enabled)
                                        .opacity(viewModel.subtitleOpacity * (segment.isStable ? 1 : 0.76))
                                        .id(segment.id)
                                    }
                            }

                            Color.clear
                                .frame(height: 1)
                                .id(bottomAnchorID)
                        }
                        .id(contentSignature)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 4)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onAppear {
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                    .onChange(of: viewModel.transcriptRevision) { _, _ in
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                    .onChange(of: contentSignature) { _, _ in
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                }
            }
            .padding(14)
            .background(sectionBackground(cornerRadius: 16))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bilingualTimelinePane(
        title: String,
        segments: [TranslationSegment]
    ) -> some View {
        GeometryReader { geometry in
            let sourceFont = adaptiveFontSize(base: viewModel.sourceFontSize, containerSize: geometry.size)
            let translationFont = adaptiveFontSize(base: viewModel.translationFontSize, containerSize: geometry.size)
            let contentSignature = transcriptSignature(for: segments)

            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                ScrollViewReader { proxy in
                    let bottomAnchorID = "timeline-bottom-anchor"
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if segments.isEmpty {
                                Text("等待音频和翻译...")
                                    .font(.system(size: translationFont, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(width: max(geometry.size.width - 16, 0), alignment: .leading)
                            } else {
                                ForEach(segments) { segment in
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(segment.sourceText)
                                            .font(.system(size: sourceFont, weight: .semibold))
                                            .foregroundStyle(sourceColor)
                                            .opacity(viewModel.subtitleOpacity * (segment.isStable ? 0.88 : 0.62))

                                        Divider()

                                        Text(segment.translatedText)
                                            .font(.system(size: translationFont, weight: .bold))
                                            .foregroundStyle(translationColor)
                                            .opacity(viewModel.subtitleOpacity * (segment.isStable ? 1 : 0.78))
                                    }
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(width: max(geometry.size.width - 18, 0), alignment: .leading)
                                    .padding(.vertical, 4)
                                    .textSelection(.enabled)
                                    .id(segment.id)
                                }
                            }

                            Color.clear
                                .frame(height: 1)
                                .id(bottomAnchorID)
                        }
                        .id(contentSignature)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 4)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onAppear {
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                    .onChange(of: viewModel.transcriptRevision) { _, _ in
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                    .onChange(of: contentSignature) { _, _ in
                        scrollToBottom(in: proxy, bottomAnchorID: bottomAnchorID)
                    }
                }
            }
            .padding(14)
            .background(sectionBackground(cornerRadius: 16))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func footer(scale: CGFloat) -> some View {
        HStack(spacing: 10) {
            if viewModel.canOpenSettings {
                Button("打开权限设置") {
                    viewModel.openRelevantSettings()
                }
                .buttonStyle(.borderless)
            }

            if viewModel.needsManualTranslationDownload {
                Button("下载翻译语言") {
                    viewModel.openTranslationLanguageSettings()
                }
                .buttonStyle(.borderless)
            }

            Text("输入：\(viewModel.audioSourceDisplayName)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            audioLevelMeter(scale: scale)

            Spacer()

            displayModeShortcuts(scale: scale)

            Text(viewModel.compactStatusText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if viewModel.latencyMilliseconds > 0 {
                Text("· \(viewModel.latencyMilliseconds) ms")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, scaled(14, by: scale))
        .padding(.vertical, scaled(7, by: scale))
        .background(sectionBackground(cornerRadius: 14))
    }

    private func displayModeShortcuts(scale: CGFloat) -> some View {
        HStack(spacing: scaled(3, by: scale)) {
            ForEach(TranscriptDisplayMode.allCases) { mode in
                displayModeShortcutButton(mode, scale: scale)
            }
        }
        .padding(scaled(2, by: scale))
        .background(
            Capsule()
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
                .overlay(
                    Capsule()
                        .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("显示模式快捷切换")
    }

    private func displayModeShortcutButton(_ mode: TranscriptDisplayMode, scale: CGFloat) -> some View {
        let isSelected = viewModel.displayMode == mode

        return Button {
            viewModel.configureDisplayMode(mode)
        } label: {
            Image(systemName: displayModeIconName(for: mode))
                .font(.system(size: max(12, 12 * scale), weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .frame(width: max(22, 24 * scale), height: max(20, 22 * scale))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.72))
        .background(
            Capsule()
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .help("显示模式：\(mode.displayName)")
        .accessibilityLabel(mode.displayName)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func displayModeIconName(for mode: TranscriptDisplayMode) -> String {
        switch mode {
        case .splitColumns:
            return "rectangle.split.2x1"
        case .bilingualTimeline:
            return "list.bullet.rectangle"
        case .translationOnly:
            return "text.bubble"
        }
    }

    private func audioLevelMeter(scale: CGFloat) -> some View {
        HStack(spacing: scaled(6, by: scale)) {
            Text("音量")
                .font(.system(size: max(10, 10 * scale), weight: .medium))
                .foregroundStyle(.secondary)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(nsColor: .separatorColor).opacity(0.34))
                    Capsule()
                        .fill(viewModel.inputLevel > 0.72 ? Color.orange : Color.green)
                        .frame(width: max(0, min(geometry.size.width, geometry.size.width * viewModel.inputLevel)))
                }
            }
            .frame(width: max(58, 76 * scale), height: max(5, 6 * scale))
        }
        .accessibilityLabel("输入音量")
        .accessibilityValue("\(Int((viewModel.inputLevel * 100).rounded()))%")
    }

    private func scrollToBottom(in proxy: ScrollViewProxy, bottomAnchorID: String) {
        DispatchQueue.main.async {
            proxy.scrollTo(bottomAnchorID, anchor: .bottom)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            proxy.scrollTo(bottomAnchorID, anchor: .bottom)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            proxy.scrollTo(bottomAnchorID, anchor: .bottom)
        }
    }

    private func transcriptSignature(
        for segments: [TranslationSegment],
        text: KeyPath<TranslationSegment, String>
    ) -> String {
        segments
            .map { segment in
                "\(segment.id.uuidString)|\(segment.isStable ? 1 : 0)|\(segment[keyPath: text])"
            }
            .joined(separator: "\n")
    }

    private func transcriptSignature(for segments: [TranslationSegment]) -> String {
        segments
            .map { segment in
                "\(segment.id.uuidString)|\(segment.isStable ? 1 : 0)|\(segment.sourceText)|\(segment.translatedText)"
            }
            .joined(separator: "\n")
    }

    private var sourceColor: Color {
        switch viewModel.sourceSubtitleColorStyle {
        case .system:
            return Color(nsColor: .secondaryLabelColor)
        case .black:
            return .black
        case .white:
            return .white
        case .yellow:
            return .yellow
        case .cyan:
            return .cyan
        case .magenta:
            return .pink
        case .red:
            return .red
        case .orange:
            return .orange
        case .green:
            return .green
        case .blue:
            return .blue
        case .indigo:
            return .indigo
        }
    }

    private var translationColor: Color {
        switch viewModel.translationSubtitleColorStyle {
        case .system:
            return Color(nsColor: .labelColor)
        case .black:
            return .black
        case .white:
            return .white
        case .yellow:
            return .yellow
        case .cyan:
            return .cyan
        case .magenta:
            return .pink
        case .red:
            return .red
        case .orange:
            return .orange
        case .green:
            return .green
        case .blue:
            return .blue
        case .indigo:
            return .indigo
        }
    }

    private func adaptiveFontSize(base: Double, containerSize: CGSize) -> Double {
        let widthScale = containerSize.width / 520
        let heightScale = containerSize.height / 320
        let scale = min(max(min(widthScale, heightScale), 0.78), 1.32)
        return max(12, base * scale)
    }

    private func windowScale(for size: CGSize) -> CGFloat {
        let widthScale = size.width / 1100
        let heightScale = size.height / 620
        return min(max(min(widthScale, heightScale), 0.8), 1.2)
    }

    private func toolbarScale(for size: CGSize) -> CGFloat {
        let widthScale = size.width / 1280
        return min(max(widthScale, 0.58), 1.0)
    }

    private func scaled(_ value: CGFloat, by scale: CGFloat) -> CGFloat {
        value * scale
    }

    private var windowBackground: some View {
        backgroundColor.opacity(viewModel.windowBackgroundOpacity)
    }

    private func sectionBackground(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(sectionBackgroundColor.opacity(min(1, viewModel.windowBackgroundOpacity + 0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        Color(nsColor: .separatorColor).opacity((colorScheme == .dark ? 0.85 : 0.55) * min(1, viewModel.windowBackgroundOpacity + 0.2)),
                        lineWidth: 1
                    )
            )
    }

    private var backgroundColor: Color {
        Color(nsColor: nsWindowBackgroundColor)
    }

    private var sectionBackgroundColor: Color {
        switch viewModel.windowBackgroundStyle {
        case .system:
            return Color(nsColor: .controlBackgroundColor)
        case .graphite:
            return Color(nsColor: NSColor(calibratedWhite: colorScheme == .dark ? 0.12 : 0.82, alpha: 1))
        case .black:
            return Color(nsColor: NSColor(calibratedWhite: colorScheme == .dark ? 0.06 : 0.92, alpha: 1))
        case .white:
            return Color(nsColor: NSColor(calibratedWhite: colorScheme == .dark ? 0.72 : 0.98, alpha: 1))
        case .blue:
            return Color(nsColor: NSColor(calibratedRed: colorScheme == .dark ? 0.06 : 0.82, green: colorScheme == .dark ? 0.10 : 0.90, blue: colorScheme == .dark ? 0.18 : 1.0, alpha: 1))
        case .green:
            return Color(nsColor: NSColor(calibratedRed: colorScheme == .dark ? 0.06 : 0.84, green: colorScheme == .dark ? 0.16 : 0.95, blue: colorScheme == .dark ? 0.12 : 0.86, alpha: 1))
        }
    }

    private var nsWindowBackgroundColor: NSColor {
        switch viewModel.windowBackgroundStyle {
        case .system:
            return .windowBackgroundColor
        case .graphite:
            return NSColor(calibratedWhite: colorScheme == .dark ? 0.08 : 0.88, alpha: 1)
        case .black:
            return NSColor(calibratedWhite: colorScheme == .dark ? 0.02 : 0.96, alpha: 1)
        case .white:
            return NSColor(calibratedWhite: colorScheme == .dark ? 0.64 : 1.0, alpha: 1)
        case .blue:
            return NSColor(calibratedRed: colorScheme == .dark ? 0.03 : 0.88, green: colorScheme == .dark ? 0.06 : 0.94, blue: colorScheme == .dark ? 0.14 : 1.0, alpha: 1)
        case .green:
            return NSColor(calibratedRed: colorScheme == .dark ? 0.03 : 0.88, green: colorScheme == .dark ? 0.12 : 0.98, blue: colorScheme == .dark ? 0.07 : 0.90, alpha: 1)
        }
    }

}

private struct TranslationPreparationTimeoutError: LocalizedError {
    var errorDescription: String? {
        "语言资源准备超时。系统在 45 秒内没有完成下载准备，通常是系统下载未开始、网络不可用，或系统确认框没有出现。请保持联网后重试。"
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let viewModel: AppViewModel
    let keepWindowPinned: Binding<Bool>
    let isPinned: Bool
    let hidesTitleBar: Bool
    let backgroundColor: NSColor
    let backgroundOpacity: Double
    let refreshToken: Int

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            OverlayWindowConfigurator.configure(
                window: window,
                isPinned: isPinned,
                hidesTitleBar: hidesTitleBar,
                backgroundColor: backgroundColor,
                backgroundOpacity: backgroundOpacity,
                refreshToken: refreshToken,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            OverlayWindowConfigurator.configure(
                window: window,
                isPinned: isPinned,
                hidesTitleBar: hidesTitleBar,
                backgroundColor: backgroundColor,
                backgroundOpacity: backgroundOpacity,
                refreshToken: refreshToken,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
    }
}

@MainActor
private final class NativeTitleBarToolbarController: NSObject, NSToolbarDelegate {
    private static let pinIdentifier = NSToolbarItem.Identifier("RealtimeInterpreterPin")
    private static let clearIdentifier = NSToolbarItem.Identifier("RealtimeInterpreterClear")
    private static let swapIdentifier = NSToolbarItem.Identifier("RealtimeInterpreterSwap")
    private static let exportIdentifier = NSToolbarItem.Identifier("RealtimeInterpreterExport")
    private static let startIdentifier = NSToolbarItem.Identifier("RealtimeInterpreterStart")

    private let toolbarIdentifier: NSToolbar.Identifier
    private var viewModel: AppViewModel
    private var keepWindowPinned: Binding<Bool>
    private weak var pinButton: NSButton?
    private weak var startButton: NSButton?

    var identifier: NSToolbar.Identifier {
        toolbarIdentifier
    }

    init(windowIdentifier: ObjectIdentifier, viewModel: AppViewModel, keepWindowPinned: Binding<Bool>) {
        self.toolbarIdentifier = NSToolbar.Identifier("RealtimeInterpreterToolbar-\(windowIdentifier.hashValue)")
        self.viewModel = viewModel
        self.keepWindowPinned = keepWindowPinned
        super.init()
    }

    func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: toolbarIdentifier)
        toolbar.delegate = self
        toolbar.displayMode = .default
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        return toolbar
    }

    func update(viewModel: AppViewModel, keepWindowPinned: Binding<Bool>) {
        self.viewModel = viewModel
        self.keepWindowPinned = keepWindowPinned
        updateButtonState()
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .flexibleSpace,
            Self.pinIdentifier,
            Self.clearIdentifier,
            Self.swapIdentifier,
            Self.exportIdentifier,
            Self.startIdentifier,
            .space
        ]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case Self.pinIdentifier:
            let button = toolbarButton(title: pinButtonTitle, action: #selector(togglePinned))
            pinButton = button
            return toolbarItem(identifier: itemIdentifier, view: button)
        case Self.clearIdentifier:
            return toolbarItem(identifier: itemIdentifier, view: toolbarButton(title: "清空", action: #selector(clearSubtitles)))
        case Self.swapIdentifier:
            return toolbarItem(identifier: itemIdentifier, view: toolbarButton(title: "互换语言", action: #selector(swapLanguageDirection)))
        case Self.exportIdentifier:
            return toolbarItem(identifier: itemIdentifier, view: toolbarButton(title: "导出⌄", action: #selector(showExportMenu)))
        case Self.startIdentifier:
            let button = toolbarButton(title: viewModel.startButtonTitle, action: #selector(startOrStop))
            startButton = button
            return toolbarItem(identifier: itemIdentifier, view: button)
        default:
            return nil
        }
    }

    private var pinButtonTitle: String {
        keepWindowPinned.wrappedValue ? "取消置顶" : "置顶"
    }

    private func toolbarButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.font = .systemFont(ofSize: 13, weight: .semibold)
        button.bezelStyle = .rounded
        button.isBordered = true
        button.setButtonType(.momentaryPushIn)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.frame = NSRect(x: 0, y: 0, width: max(44, button.intrinsicContentSize.width + 12), height: 28)
        button.keyEquivalent = keyEquivalent(for: action)
        button.keyEquivalentModifierMask = keyEquivalentModifiers(for: action)
        return button
    }

    private func keyEquivalent(for action: Selector) -> String {
        switch action {
        case #selector(clearSubtitles):
            return "k"
        case #selector(swapLanguageDirection):
            return "r"
        case #selector(startOrStop):
            return " "
        default:
            return ""
        }
    }

    private func keyEquivalentModifiers(for action: Selector) -> NSEvent.ModifierFlags {
        keyEquivalent(for: action).isEmpty ? [] : [.command]
    }

    private func toolbarItem(identifier: NSToolbarItem.Identifier, view: NSView) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.view = view
        item.visibilityPriority = .high
        return item
    }

    private func updateButtonState() {
        pinButton?.title = pinButtonTitle
        startButton?.title = viewModel.startButtonTitle
        startButton?.isEnabled = viewModel.canTriggerPrimaryAction
    }

    @objc private func togglePinned(_ sender: Any?) {
        keepWindowPinned.wrappedValue.toggle()
        updateButtonState()
    }

    @objc private func clearSubtitles(_ sender: Any?) {
        viewModel.clearSubtitles()
    }

    @objc private func swapLanguageDirection(_ sender: Any?) {
        viewModel.swapLanguageDirection()
    }

    @objc private func startOrStop(_ sender: Any?) {
        viewModel.startOrStop()
        updateButtonState()
    }

    @objc private func showExportMenu(_ sender: NSButton) {
        let menu = NSMenu()
        addExportItem("导出 Word (.docx)", action: #selector(exportWord), to: menu)
        addExportItem("导出 TXT (.txt)", action: #selector(exportTXT), to: menu)
        addExportItem("导出 Markdown (.md)", action: #selector(exportMarkdown), to: menu)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 2), in: sender)
    }

    private func addExportItem(_ title: String, action: Selector, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func exportWord(_ sender: Any?) {
        viewModel.exportTranscript(as: .word)
    }

    @objc private func exportTXT(_ sender: Any?) {
        viewModel.exportTranscript(as: .txt)
    }

    @objc private func exportMarkdown(_ sender: Any?) {
        viewModel.exportTranscript(as: .markdown)
    }
}

@MainActor
private enum OverlayWindowConfigurator {
    private static var configuredWindows = Set<ObjectIdentifier>()
    private static var positionedWindows = Set<ObjectIdentifier>()
    private static var hiddenTitleBarWindows = Set<ObjectIdentifier>()
    private static var nativeToolbarControllers: [ObjectIdentifier: NativeTitleBarToolbarController] = [:]
    private static var clickActivationMonitors: [ObjectIdentifier: Any] = [:]
    private static weak var primaryWindow: NSWindow?

    static func configure(
        window: NSWindow,
        isPinned: Bool,
        hidesTitleBar: Bool,
        backgroundColor: NSColor,
        backgroundOpacity: Double,
        refreshToken: Int,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        _ = refreshToken
        let identifier = ObjectIdentifier(window)
        if let primaryWindow,
           primaryWindow !== window,
           primaryWindow.isVisible {
            window.close()
            return
        }
        primaryWindow = window
        ensureClickActivationMonitor(for: window)

        if !configuredWindows.contains(identifier) {
            configuredWindows.insert(identifier)

            window.title = "实时同传助手"
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            if #available(macOS 11.0, *) {
                window.titlebarSeparatorStyle = .automatic
                window.toolbarStyle = .unifiedCompact
            }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.hidesOnDeactivate = false
            window.styleMask.insert(.resizable)
            window.styleMask.insert(.miniaturizable)
            window.styleMask.insert(.closable)
            window.styleMask.insert(.titled)
            window.minSize = NSSize(width: 920, height: 300)
        }

        window.level = isPinned ? .floating : .normal
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = hidesTitleBar ? .clear : backgroundColor.withAlphaComponent(CGFloat(backgroundOpacity))
        if hidesTitleBar {
            window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
        } else {
            window.collectionBehavior.subtract([.canJoinAllSpaces, .fullScreenAuxiliary])
        }
        configureTitleBar(
            for: window,
            hidesTitleBar: hidesTitleBar,
            viewModel: viewModel,
            keepWindowPinned: keepWindowPinned
        )
        if hidesTitleBar {
            scheduleHiddenTitleBarEnforcement(for: window)
            applyRoundedContentMask(to: window, isEnabled: true)
        } else {
            applyRoundedContentMask(to: window, isEnabled: false)
        }
        if !positionedWindows.contains(identifier),
           let screen = window.screen ?? NSScreen.main {
            positionedWindows.insert(identifier)
            let width: CGFloat = 1040
            let height: CGFloat = 430
            let origin = CGPoint(
                x: screen.frame.midX - width / 2,
                y: screen.frame.midY - height / 2 - 80
            )
            window.setFrame(CGRect(origin: origin, size: CGSize(width: width, height: height)), display: true)
        }
    }

    private static func configureTitleBar(
        for window: NSWindow,
        hidesTitleBar: Bool,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        let identifier = ObjectIdentifier(window)
        let wasHiddenTitleBar = hiddenTitleBarWindows.contains(identifier)

        if hidesTitleBar {
            hiddenTitleBarWindows.insert(identifier)
            window.title = ""
            window.styleMask = [.borderless, .resizable]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            removeNativeToolbar(from: window)
            window.isMovableByWindowBackground = true
        } else {
            let needsDelayedToolbarRestore = wasHiddenTitleBar || !window.styleMask.contains(.titled) || window.toolbar == nil
            hiddenTitleBarWindows.remove(identifier)
            restoreStandardTitleBar(
                for: window,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
            if needsDelayedToolbarRestore {
                scheduleStandardTitleBarRestore(
                    for: window,
                    viewModel: viewModel,
                    keepWindowPinned: keepWindowPinned
                )
            }
        }

        window.standardWindowButton(.closeButton)?.isHidden = hidesTitleBar
        window.standardWindowButton(.miniaturizeButton)?.isHidden = hidesTitleBar
        window.standardWindowButton(.zoomButton)?.isHidden = hidesTitleBar

        if #available(macOS 11.0, *) {
            window.titlebarSeparatorStyle = hidesTitleBar ? .none : .automatic
        }
    }

    private static func installNativeToolbar(
        on window: NSWindow,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        let identifier = ObjectIdentifier(window)
        let controller = nativeToolbarControllers[identifier] ?? NativeTitleBarToolbarController(
            windowIdentifier: identifier,
            viewModel: viewModel,
            keepWindowPinned: keepWindowPinned
        )
        nativeToolbarControllers[identifier] = controller
        controller.update(viewModel: viewModel, keepWindowPinned: keepWindowPinned)

        if window.toolbar?.identifier != controller.identifier {
            window.toolbar = controller.makeToolbar()
        }
        window.toolbar?.isVisible = true
        window.toolbar?.validateVisibleItems()
    }

    private static func removeNativeToolbar(from window: NSWindow) {
        window.toolbar = nil
    }

    private static func scheduleStandardTitleBarRestore(
        for window: NSWindow,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        DispatchQueue.main.async {
            restoreStandardTitleBarIfNeeded(
                for: window,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            restoreStandardTitleBarIfNeeded(
                for: window,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            restoreStandardTitleBarIfNeeded(
                for: window,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            restoreStandardTitleBarIfNeeded(
                for: window,
                viewModel: viewModel,
                keepWindowPinned: keepWindowPinned
            )
        }
    }

    private static func restoreStandardTitleBarIfNeeded(
        for window: NSWindow,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        guard !hiddenTitleBarWindows.contains(ObjectIdentifier(window)) else { return }
        restoreStandardTitleBar(
            for: window,
            viewModel: viewModel,
            keepWindowPinned: keepWindowPinned
        )
    }

    private static func scheduleHiddenTitleBarEnforcement(for window: NSWindow) {
        enforceHiddenTitleBar(for: window)
        DispatchQueue.main.async {
            enforceHiddenTitleBar(for: window)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            enforceHiddenTitleBar(for: window)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            enforceHiddenTitleBar(for: window)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            enforceHiddenTitleBar(for: window)
        }
    }

    private static func enforceHiddenTitleBar(for window: NSWindow) {
        guard hiddenTitleBarWindows.contains(ObjectIdentifier(window)) else { return }
        window.title = ""
        window.styleMask = [.borderless, .resizable]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.hidesOnDeactivate = false
        removeNativeToolbar(from: window)
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        if #available(macOS 11.0, *) {
            window.titlebarSeparatorStyle = .none
        }
    }

    private static func applyRoundedContentMask(to window: NSWindow, isEnabled: Bool) {
        guard let contentView = window.contentView else { return }
        contentView.wantsLayer = true
        contentView.layer?.cornerCurve = .continuous
        contentView.layer?.cornerRadius = isEnabled ? 18 : 0
        contentView.layer?.masksToBounds = isEnabled
    }

    private static func restoreStandardTitleBar(
        for window: NSWindow,
        viewModel: AppViewModel,
        keepWindowPinned: Binding<Bool>
    ) {
        guard !hiddenTitleBarWindows.contains(ObjectIdentifier(window)) else {
            enforceHiddenTitleBar(for: window)
            return
        }

        window.title = "实时同传助手"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        if #available(macOS 11.0, *) {
            window.toolbarStyle = .unifiedCompact
        }
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.standardWindowButton(.closeButton)?.isHidden = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = false
        window.standardWindowButton(.zoomButton)?.isHidden = false
        installNativeToolbar(
            on: window,
            viewModel: viewModel,
            keepWindowPinned: keepWindowPinned
        )
        window.displayIfNeeded()
    }

    private static func bringWindowForward(_ window: NSWindow, activate: Bool) {
        if activate {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private static func scheduleFrontProtection(for window: NSWindow, activate: Bool) {
        bringWindowForward(window, activate: activate)
        DispatchQueue.main.async {
            bringWindowForward(window, activate: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            bringWindowForward(window, activate: false)
        }
    }

    private static func ensureClickActivationMonitor(for window: NSWindow) {
        let identifier = ObjectIdentifier(window)

        if clickActivationMonitors[identifier] == nil {
            clickActivationMonitors[identifier] = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak window] event in
                guard let window, event.window === window else { return event }
                if !NSApp.isActive || !window.isKeyWindow {
                    scheduleFrontProtection(for: window, activate: true)
                }
                return event
            }
        }
    }
}
