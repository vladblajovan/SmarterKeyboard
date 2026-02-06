import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            OnboardingView()
                .tabItem {
                    Label("Configurare", systemImage: "keyboard")
                }
                .tag(0)

            SettingsView()
                .tabItem {
                    Label("Setări", systemImage: "gear")
                }
                .tag(1)
        }
        .tint(.blue)
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    @State private var currentStep = 0

    private let steps = [
        OnboardingStep(
            icon: "keyboard.fill",
            title: "Bun venit la SmarterKeyboard",
            description: "O tastatură românească inteligentă cu autocorecție avansată și predicții bazate pe inteligență artificială.",
            action: nil
        ),
        OnboardingStep(
            icon: "gear",
            title: "Pasul 1: Adaugă tastatura",
            description: "Deschide Setări → General → Tastatură → Tastaturi → Adaugă tastatură nouă → SmarterKeyboard",
            action: "Deschide Setări"
        ),
        OnboardingStep(
            icon: "lock.shield",
            title: "Pasul 2: Permite acces complet",
            description: "Pentru predicții personalizate, permite accesul complet în setările tastaturii. Datele tale rămân pe dispozitiv.",
            action: nil
        ),
        OnboardingStep(
            icon: "checkmark.circle.fill",
            title: "Gata!",
            description: "Tastatura ta inteligentă este pregătită. Apasă pe 🌐 în orice câmp de text pentru a o selecta.",
            action: nil
        ),
    ]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Progress indicator
                HStack(spacing: 8) {
                    ForEach(0..<steps.count, id: \.self) { index in
                        Capsule()
                            .fill(index <= currentStep ? Color.blue : Color.gray.opacity(0.3))
                            .frame(height: 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                Spacer()

                // Content
                let step = steps[currentStep]

                VStack(spacing: 24) {
                    Image(systemName: step.icon)
                        .font(.system(size: 64))
                        .foregroundColor(.blue)
                        .padding(.bottom, 8)

                    Text(step.title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .multilineTextAlignment(.center)

                    Text(step.description)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    if let action = step.action {
                        Button(action: {
                            openSettings()
                        }) {
                            Text(action)
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .cornerRadius(12)
                        }
                        .padding(.horizontal, 40)
                    }
                }

                Spacer()

                // Navigation buttons
                HStack {
                    if currentStep > 0 {
                        Button("Înapoi") {
                            withAnimation { currentStep -= 1 }
                        }
                        .foregroundColor(.secondary)
                    }

                    Spacer()

                    if currentStep < steps.count - 1 {
                        Button("Continuă") {
                            withAnimation { currentStep += 1 }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .navigationTitle("SmarterKeyboard")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

struct OnboardingStep {
    let icon: String
    let title: String
    let description: String
    let action: String?
}

// MARK: - Settings View

struct SettingsView: View {
    @AppStorage("autocorrectEnabled", store: UserDefaults(suiteName: SharedDefaults.suiteName))
    private var autocorrectEnabled = true

    @AppStorage("predictionsEnabled", store: UserDefaults(suiteName: SharedDefaults.suiteName))
    private var predictionsEnabled = true

    @AppStorage("hapticFeedbackEnabled", store: UserDefaults(suiteName: SharedDefaults.suiteName))
    private var hapticFeedbackEnabled = true

    @AppStorage("soundEnabled", store: UserDefaults(suiteName: SharedDefaults.suiteName))
    private var soundEnabled = true

    @AppStorage("learnFromTyping", store: UserDefaults(suiteName: SharedDefaults.suiteName))
    private var learnFromTyping = true

    @State private var showClearAlert = false

    var body: some View {
        NavigationView {
            List {
                // AI Features
                Section {
                    Toggle("Autocorecție", isOn: $autocorrectEnabled)
                    Toggle("Predicții", isOn: $predictionsEnabled)
                    Toggle("Învață din scriere", isOn: $learnFromTyping)
                } header: {
                    Text("Funcții AI")
                } footer: {
                    Text("Tastatura învață din ceea ce scrii pentru a oferi predicții mai bune. Toate datele rămân pe dispozitiv.")
                }

                // Feedback
                Section("Feedback") {
                    Toggle("Feedback haptic", isOn: $hapticFeedbackEnabled)
                    Toggle("Sunete taste", isOn: $soundEnabled)
                }

                // Language Info
                Section {
                    HStack {
                        Text("Limbă")
                        Spacer()
                        Text("Română")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Diacritice")
                        Spacer()
                        Text("ă â î ș ț")
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("Limbă")
                }

                // Data
                Section {
                    Button(role: .destructive) {
                        showClearAlert = true
                    } label: {
                        Text("Șterge datele învățate")
                    }
                } header: {
                    Text("Date")
                } footer: {
                    Text("Șterge toate cuvintele și frecvențele învățate din scrierea ta.")
                }

                // About
                Section("Despre") {
                    HStack {
                        Text("Versiune")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Motor AI")
                        Spacer()
                        Text("N-Gram + Contextual")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Setări")
            .alert("Șterge datele?", isPresented: $showClearAlert) {
                Button("Anulează", role: .cancel) {}
                Button("Șterge", role: .destructive) {
                    clearLearnedData()
                }
            } message: {
                Text("Această acțiune va șterge toate cuvintele și contextele învățate. Nu poate fi anulată.")
            }
        }
    }

    private func clearLearnedData() {
        SharedDefaults.suite.removeObject(forKey: SharedDefaults.Key.userBigramFrequencies.rawValue)
        SharedDefaults.suite.removeObject(forKey: SharedDefaults.Key.typingHistory.rawValue)
    }
}

#Preview {
    ContentView()
}
