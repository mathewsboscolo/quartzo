import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    @MainActor lazy var store = MobileStore()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in
            await store.sync()
            completionHandler(.newData)
        }
    }
}

@main
struct QuartzoApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(delegate.store)
                .preferredColorScheme(.dark)
                .tint(Theme.violet)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            delegate.store.reconcile()
            Task { await delegate.store.sync() }
        }
    }
}

struct RootView: View {
    @Environment(MobileStore.self) private var store

    var body: some View {
        Group {
            if store.authorized {
                TabView {
                    FocusTab().tabItem { Label("Focus", systemImage: "scope") }
                    BlockListTab().tabItem { Label("Block list", systemImage: "nosign") }
                    SchedulesTab().tabItem { Label("Schedules", systemImage: "calendar") }
                    StatsTab().tabItem { Label("Stats", systemImage: "chart.bar.fill") }
                }
            } else {
                OnboardingView()
            }
        }
        .overlay(alignment: .top) {
            if let toast = store.toast {
                Text(toast)
                    .font(.system(size: 14))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.border))
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.toast)
    }
}

struct OnboardingView: View {
    @Environment(MobileStore.self) private var store

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 18) {
                Spacer()
                Gem(size: 96)
                Text("Quartzo").font(.system(size: 34, weight: .semibold))
                Text("Block distracting apps and sites while you focus. Quartzo uses Screen Time, so iOS asks for your permission once.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                Spacer()
                Button("Allow Screen Time access") { Task { await store.requestAuthorization() } }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 24)
                Text("Your data stays on your devices and in your iCloud.")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 12)
            }
        }
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 30, weight: .bold))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
