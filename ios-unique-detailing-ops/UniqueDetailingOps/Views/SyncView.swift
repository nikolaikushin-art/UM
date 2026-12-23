import SwiftUI
import UIKit

/// Paste-a-code form, used on the first-run screen and on the sync page.
struct JoinWithCodeForm: View {
    @Environment(AppStore.self) private var store
    @State private var code: String = ""
    @State private var errorMessage: String?
    @State private var isScanning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let errorMessage {
                InlineErrorBanner(message: errorMessage)
            }
            LabeledTextField(
                title: L10n.t("Susiejimo kodas", "Pairing code", "Код подключения"),
                placeholder: "UMW1.…",
                text: $code
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if PairingQRScanner.isAvailable {
                Button {
                    isScanning = true
                } label: {
                    Label(L10n.t("Nuskenuoti QR kodą", "Scan the QR code", "Сканировать QR-код"), systemImage: "qrcode.viewfinder")
                        .font(.app(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.accent.opacity(0.1), in: .rect(cornerRadius: Theme.controlRadius))
                }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("pairing.scan")
            }
            PrimaryActionButton(
                title: L10n.t("Prisijungti prie studijos", "Join the studio", "Подключиться к студии"),
                systemImage: "link",
                isEnabled: !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                join(code)
            }
            Text(L10n.t(
                "Šio įrenginio įrašai bus pakeisti studijos duomenimis; po to prisijunkite savo paskyra.",
                "This device's records are replaced by the studio's data; then sign in with your own account.",
                "Записи этого устройства будут заменены данными студии; затем войдите своей учётной записью."
            ))
            .font(.app(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $isScanning) {
            NavigationStack {
                PairingQRScanner { scanned in
                    isScanning = false
                    code = scanned
                    join(scanned)
                }
                .ignoresSafeArea()
                .navigationTitle(L10n.t("Nuskenuokite kodą", "Scan the code", "Сканируйте код"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { isScanning = false }
                    }
                }
            }
        }
    }

    private func join(_ text: String) {
        guard let config = Pairing.decode(text) else {
            errorMessage = L10n.t("Neteisingas susiejimo kodas.", "Invalid pairing code.", "Неверный код подключения.")
            return
        }
        errorMessage = nil
        store.joinStudio(config)
    }
}

/// Studio → Sync between devices.
struct SyncView: View {
    @Environment(AppStore.self) private var store
    @State private var url: String = ""
    @State private var anonKey: String = ""
    @State private var studioKey: String = ""
    @State private var errorMessage: String?
    @State private var copied = false
    @State private var showsQR = false

    private var phase: SyncPhase { store.syncPhase }

    private var phaseTint: Color {
        switch phase {
        case .idle: return Theme.success
        case .error: return Theme.accent
        case .offline: return Theme.warning
        default: return Theme.textPrimary
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                statusCard
                if let config = store.sync.config {
                    Button {
                        store.syncNow()
                    } label: {
                        Label(L10n.t("Sinchronizuoti dabar", "Sync now", "Синхронизировать сейчас"), systemImage: "arrow.triangle.2.circlepath")
                            .font(.app(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: 24))
                    }
                    .buttonStyle(.pressable)
                    if store.can(.staffManage) {
                        pairingCard(config)
                    }
                } else if store.can(.staffManage) {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: L10n.t("Prisijungti su kodu", "Join with a code", "Подключиться по коду"))
                        JoinWithCodeForm()
                    }
                    .brandCard()
                    setupCard
                } else {
                    note(L10n.t("Sinchronizavimą įjungia studijos vadovas.", "Sync is set up by the studio manager.", "Синхронизацию настраивает руководитель студии."))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .brandCard()
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .scrollPageWidth(720)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.app(size: 13))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: L10n.t("Būsena", "Status", "Состояние"))
            InfoRow(
                symbol: store.sync.config == nil ? "icloud.slash" : "icloud.fill",
                title: L10n.t("Ryšys", "Connection", "Связь"),
                value: phase.title,
                tint: phaseTint
            )
            InfoRow(
                symbol: "clock.arrow.circlepath",
                title: L10n.t("Paskutinis sinchronizavimas", "Last sync", "Последняя синхронизация"),
                value: store.sync.lastSyncAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—"
            )
            if let config = store.sync.config {
                InfoRow(symbol: "server.rack", title: L10n.t("Serveris", "Server", "Сервер"), value: URL(string: config.url)?.host() ?? config.url)
            }
            if phase == .error, let error = store.sync.lastError {
                InlineErrorBanner(message: error)
            }
            note(L10n.t(
                "Visi studijos įrenginiai — iPhone, iPad, Android ir kompiuteriai — mato tuos pačius užsakymus, klientus, sandėlį, kainas ir darbuotojus. Pakeitimai persiunčiami per kelias sekundes; be ryšio programa dirba toliau ir išsiunčia pakeitimus vėliau.",
                "Every studio device — iPhone, iPad, Android and computers — sees the same orders, clients, stock, prices and staff. Changes travel within seconds; offline, the app keeps working and sends changes later.",
                "Все устройства студии — iPhone, iPad, Android и компьютеры — видят одни и те же заказы, клиентов, склад, цены и сотрудников. Изменения доходят за несколько секунд; без связи приложение работает дальше и отправит изменения позже."
            ))
        }
        .brandCard()
    }

    private func pairingCard(_ config: SyncConfig) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Prijungti kitą įrenginį", "Connect another device", "Подключить другое устройство"))
            note(L10n.t(
                "Naujame telefone prisijungimo ekrane spauskite „Susieti įrenginį“ ir nuskenuokite QR kodą (arba įklijuokite nukopijuotą kodą). Kodą laikykite paslaptyje — jis atveria studijos duomenis.",
                "On the new phone's sign-in screen tap “Link this device” and scan the QR code (or paste the copied code). Keep the code secret — it unlocks the studio's data.",
                "На новом телефоне на экране входа нажмите «Подключить устройство» и отсканируйте QR-код (или вставьте скопированный код). Храните код в секрете — он открывает данные студии."
            ))
            if showsQR {
                PairingQRCode(text: Pairing.encode(config))
                    .frame(maxWidth: 260)
                    .frame(maxWidth: .infinity)
            }
            Button {
                withAnimation { showsQR.toggle() }
            } label: {
                Label(
                    showsQR ? L10n.t("Slėpti QR kodą", "Hide the QR code", "Скрыть QR-код") : L10n.t("Rodyti QR kodą", "Show the QR code", "Показать QR-код"),
                    systemImage: "qrcode"
                )
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.accent.opacity(0.1), in: .rect(cornerRadius: Theme.controlRadius))
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("pairing.showQR")
            PrimaryActionButton(
                title: copied ? L10n.t("Nukopijuota", "Copied", "Скопировано") : L10n.t("Kopijuoti susiejimo kodą", "Copy pairing code", "Скопировать код подключения"),
                systemImage: copied ? "checkmark" : "doc.on.doc"
            ) {
                UIPasteboard.general.string = Pairing.encode(config)
                copied = true
            }
            Button(role: .destructive) {
                store.disconnectSync()
            } label: {
                Text(L10n.t("Atjungti šį įrenginį", "Disconnect this device", "Отключить это устройство"))
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.pressable)
        }
        .brandCard()
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Sukurti studijos sinchronizavimą", "Set up studio sync", "Настроить синхронизацию студии"))
            note(L10n.t(
                "Paprastai nereikia: įrenginys susiejamas kodu. Rankiniu būdu — sinchronizavimo API adresas ir programėlės raktas (docs/DEPLOY.md).",
                "Usually not needed: devices are linked with a code. Manually: the sync API address and the app key (docs/DEPLOY.md).",
                "Обычно не нужно: устройство подключается кодом. Вручную — адрес API синхронизации и ключ приложения (docs/DEPLOY.md)."
            ))
            if let errorMessage {
                InlineErrorBanner(message: errorMessage)
            }
            LabeledTextField(title: L10n.t("Serverio adresas", "Server URL", "Адрес сервера"), placeholder: "https://…neon.tech", text: $url)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            LabeledTextField(title: L10n.t("Programėlės raktas", "App key", "Ключ приложения"), placeholder: "eyJhbGciOi…", text: $anonKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            LabeledTextField(title: L10n.t("Studijos raktas", "Studio key", "Ключ студии"), placeholder: "", text: $studioKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button {
                studioKey = Pairing.generateStudioKey()
            } label: {
                Label(L10n.t("Sugeneruoti studijos raktą", "Generate studio key", "Создать ключ студии"), systemImage: "key.fill")
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 22))
            }
            .buttonStyle(.pressable)
            PrimaryActionButton(title: L10n.t("Įjungti sinchronizavimą", "Turn on sync", "Включить синхронизацию"), systemImage: "icloud.fill") {
                let next = SyncConfig(
                    url: url.trimmingCharacters(in: .whitespacesAndNewlines),
                    anonKey: anonKey.trimmingCharacters(in: .whitespacesAndNewlines),
                    studioKey: studioKey.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                guard next.isValid else {
                    errorMessage = L10n.t(
                        "Patikrinkite adresą (https://…), programėlės raktą ir studijos raktą (bent 32 simboliai).",
                        "Check the address (https://…), the app key and the studio key (32+ characters).",
                        "Проверьте адрес (https://…), ключ приложения и ключ студии (не короче 32 символов)."
                    )
                    return
                }
                errorMessage = nil
                store.connectSync(next)
            }
        }
        .brandCard()
    }
}
