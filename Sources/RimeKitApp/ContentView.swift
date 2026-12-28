import SwiftUI

struct ContentView: View {
    @Bindable var viewModel: AppViewModel
    @State private var selectedDockTab: DockTab = .palette
    @State private var showLogPopover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                DesignTokens.stone
                RadialGradient(colors: [Color.white.opacity(0.28), Color(hex: 0x1F2421, alpha: 0.025)], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 40, endRadius: 520)
            }.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar.padding(.top, 0).padding(.leading, 82).padding(.trailing, 20)
                zenStage.frame(maxWidth: .infinity, maxHeight: .infinity)
                BottomDockView(viewModel: viewModel, selectedTab: $selectedDockTab).padding(.horizontal, 24).padding(.bottom, 20)
            }.ignoresSafeArea(.container, edges: .top)

            if let message = viewModel.toastMessage {
                toastBanner(message: message, tone: viewModel.toastTone)
                    .padding(.bottom, 208).transition(.opacity.combined(with: .move(edge: .bottom))).zIndex(10)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: viewModel.toastMessage)
        .foregroundStyle(DesignTokens.ink)
        .preferredColorScheme(.light)
        .background(WindowChromeConfigurator(title: "RimeKit"))
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Text("RimeKit").font(DesignTokens.appTitleFont).foregroundStyle(DesignTokens.ink)
            Spacer(minLength: 16)
            HStack(spacing: 6) {
                statusPill(viewModel.icePillLabel, active: viewModel.iceEnabled && viewModel.iceInstalled)
                statusPill(viewModel.modelPillLabel, active: viewModel.wanxiangEnabled && viewModel.modelInstalled)
            }
            Button { showLogPopover.toggle() } label: {
                HStack(spacing: 4) { Image(systemName: "doc.text").font(.system(size: 11, weight: .medium)); Text("记录") }
            }
            .buttonStyle(WarmQuietButtonStyle(height: 28))
            .popover(isPresented: $showLogPopover, arrowEdge: .bottom) { logPopoverContent }

            Button("撤回") { Task { await viewModel.restoreLatest() } }
                .buttonStyle(WarmQuietButtonStyle(height: 28)).disabled(!viewModel.canRestore).help("撤回上次写入")

            Button {
                viewModel.clampNumericFields(); Task { await viewModel.saveAppearance() }
            } label: {
                HStack(spacing: 5) {
                    if viewModel.isDirty { Circle().fill(DesignTokens.dock).frame(width: 5, height: 5) }
                    Text("保存外观")
                }
            }
            .buttonStyle(SagePrimaryButtonStyle(height: 28)).disabled(!viewModel.canSaveAppearance)
        }.frame(height: 52)
    }

    private func statusPill(_ title: String, active: Bool) -> some View {
        Button { selectedDockTab = .presets } label: {
            HStack(spacing: 5) {
                Circle().fill(active ? DesignTokens.sage : DesignTokens.quiet.opacity(0.65)).frame(width: 6, height: 6)
                Text(title)
            }
        }.buttonStyle(StatusPillButtonStyle())
    }

    private var zenStage: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                if !viewModel.isSquirrelInstalled || viewModel.isExampleMode || !viewModel.missingConfigFiles.isEmpty {
                    OnboardingBannerView(isSquirrelInstalled: viewModel.isSquirrelInstalled, isExampleMode: viewModel.isExampleMode, missingConfigFiles: viewModel.missingConfigFiles) {
                        Task { await viewModel.reloadFromDisk(showFeedback: true) }
                    }.padding(.horizontal, 24).padding(.top, 10)
                }
                Spacer(minLength: 12)
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            appearanceSlotToggle
                            HStack(spacing: 6) {
                                Text("·").opacity(0.45)
                                Text(viewModel.isHorizontal ? "横排" : "竖排"); Text("·").opacity(0.45)
                                Text("\(viewModel.fontPoint)pt").monospacedDigit()
                            }.font(DesignTokens.captionFont).foregroundStyle(DesignTokens.muted)
                        }

                        CandidatePreviewView(state: viewModel.previewState(for: viewModel.activeSchemeId), maxAvailableWidth: geo.size.width)
                    }
                    TrialTextField(text: $viewModel.trialText, placeholder: "用鼠须管试打：例如 zhongguo")
                }
                Spacer(minLength: 16)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var logPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(viewModel.hasLogContent ? "上次写入了什么" : "还没有写入记录").font(DesignTokens.bodySemiboldFont).foregroundStyle(DesignTokens.ink)
                Spacer()
                if viewModel.hasLogContent { Text("\(viewModel.logEntries.count) 条").font(DesignTokens.captionFont).monospacedDigit().foregroundStyle(DesignTokens.quiet) }
            }
            Divider()
            ScrollView {
                Text(viewModel.hasLogContent ? viewModel.formattedLogText : "保存外观或开关方案后，这里会记录每次改动和部署日志。")
                    .font(DesignTokens.logFont).foregroundStyle(viewModel.hasLogContent ? DesignTokens.muted : DesignTokens.quiet)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: 360, height: 220)
        }.padding(14).background(DesignTokens.dock).preferredColorScheme(.light)
    }

    private func toastBanner(message: String, tone: StatusTone) -> some View {
        let dot: Color = tone == .ok ? DesignTokens.ok : (tone == .err ? DesignTokens.err : DesignTokens.sage)
        return HStack(spacing: 8) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(message).font(DesignTokens.labelMediumFont).monospacedDigit()
                .foregroundStyle(tone == .err ? DesignTokens.err : DesignTokens.ink).lineLimit(2)
            if tone == .err {
                Button { viewModel.dismissToast() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(DesignTokens.quiet) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(DesignTokens.dock))
        .overlay(Capsule().strokeBorder(tone == .err ? DesignTokens.err.opacity(0.35) : DesignTokens.whisper, lineWidth: 1))
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.10), radius: 12, x: 0, y: 6)
    }

    private var appearanceSlotToggle: some View {
        HStack(spacing: 2) {
            slotToggleButton(icon: "sun.max", title: "浅色 · \(viewModel.lightSchemeShortName)", active: viewModel.activeAppearanceSlot == .light) {
                viewModel.activeAppearanceSlot = .light
            }
            slotToggleButton(icon: "moon", title: "深色 · \(viewModel.darkSchemeShortName)", active: viewModel.activeAppearanceSlot == .dark) {
                viewModel.activeAppearanceSlot = .dark
            }
        }
        .padding(2)
        .background(Capsule().fill(DesignTokens.track))
        .overlay(Capsule().strokeBorder(DesignTokens.hair, lineWidth: 1))
        .help("点击切换正在编辑的浅色 / 深色模式配色，底部配色栏可分别指定")
    }

    private func slotToggleButton(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if reduceMotion { action() } else { withAnimation(.easeOut(duration: 0.16)) { action() } }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
                Text(title).font(active ? DesignTokens.captionSemiboldFont : DesignTokens.captionFont).lineLimit(1)
            }
            .foregroundStyle(active ? DesignTokens.ink : DesignTokens.muted)
            .padding(.horizontal, 9).frame(height: 22)
            .background(Capsule().fill(active ? DesignTokens.dock : .clear).shadow(color: active ? Color(hex: 0x1F2421, alpha: 0.08) : .clear, radius: 1.5, x: 0, y: 0.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
