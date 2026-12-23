import SwiftUI
import UIKit
import DogewalletCore

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var path: [OnboardingRoute] = []
    @State private var importText = ""
    @State private var error: String?
    @State private var verifyingBackup = false
    @State private var quizPositions: [Int] = []
    @State private var quizAnswers = ["", "", ""]

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 28) {
                Spacer()
                Text("Dogewallet")
                    .font(.system(size: 42, weight: .semibold, design: .rounded))
                    .foregroundStyle(DogeTheme.ink)
                Text("The simplest Dogecoin wallet.")
                    .font(.title3)
                    .foregroundStyle(DogeTheme.muted)
                Spacer()
                Button("Create wallet") {
                    do {
                        try model.beginCreate()
                        path.append(.backup)
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Import recovery phrase") {
                    path.append(.importPhrase)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(28)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationDestination(for: OnboardingRoute.self) { route in
                switch route {
                case .backup:
                    backupView
                case .importPhrase:
                    importView
                }
            }
            .alert("Could not continue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var backupView: some View {
        let words = (model.pendingMnemonic ?? "").split(separator: " ").map(String.init)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if verifyingBackup {
                    Text("Verify backup")
                        .font(.title2.weight(.semibold))
                    Text("Enter the requested words from your recovery phrase.")
                        .foregroundStyle(DogeTheme.muted)
                    ForEach(Array(quizPositions.enumerated()), id: \.offset) { index, position in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Word #\(position)")
                                .font(.subheadline)
                                .foregroundStyle(DogeTheme.muted)
                            QuizWordField(text: answerBinding(index))
                                .frame(height: 44)
                                .padding(.horizontal, 12)
                                .background(DogeTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    Button("Back to words") {
                        verifyingBackup = false
                        quizAnswers = ["", "", ""]
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("Verify") {
                        guard BackupQuiz.verify(
                            mnemonic: model.pendingMnemonic ?? "",
                            positions: quizPositions,
                            answers: quizAnswers
                        ) else {
                            error = "Those words do not match your recovery phrase."
                            return
                        }
                        do { try model.confirmCreate() } catch { self.error = error.localizedDescription }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    Text("Write these 12 words down")
                        .font(.title2.weight(.semibold))
                    Text("Anyone with this phrase can spend your Dogecoin. Store it offline.")
                        .foregroundStyle(DogeTheme.muted)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                            HStack {
                                Text("\(index + 1)")
                                    .foregroundStyle(DogeTheme.muted)
                                    .frame(width: 22, alignment: .leading)
                                Text(word)
                                    .font(.body.weight(.medium))
                                    .textSelection(.disabled)
                                Spacer()
                            }
                            .padding(12)
                            .background(DogeTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    Button("Continue") {
                        quizPositions = BackupQuiz.positions()
                        quizAnswers = ["", "", ""]
                        verifyingBackup = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(DogeTheme.paper.ignoresSafeArea())
    }

    private func answerBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { quizAnswers.indices.contains(index) ? quizAnswers[index] : "" },
            set: { newValue in
                guard quizAnswers.indices.contains(index) else { return }
                quizAnswers[index] = newValue
            }
        )
    }

    private var importView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Import wallet")
                    .font(.title2.weight(.semibold))
                Text("Enter your 12–24 word recovery phrase.")
                    .foregroundStyle(DogeTheme.muted)
                MnemonicImportEditor(text: $importText)
                    .frame(minHeight: 140)
                    .padding(8)
                    .background(DogeTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button("Import") {
                    do { try model.importMnemonic(importText) } catch { self.error = error.localizedDescription }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(DogeTheme.paper.ignoresSafeArea())
    }
}

enum OnboardingRoute: Hashable {
    case backup
    case importPhrase
}

/// UITextField so quiz answers cannot be autocorrected, capitalized, or learned.
private struct QuizWordField: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.font = .preferredFont(forTextStyle: .body)
        field.textColor = UIColor(DogeTheme.ink)
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.smartInsertDeleteType = .no
        field.keyboardType = .asciiCapable
        field.returnKeyType = .done
        field.textContentType = nil
        if #available(iOS 17.0, *) {
            field.inlinePredictionType = .no
        }
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func changed(_ field: UITextField) {
            text.wrappedValue = field.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }
    }
}

/// UITextView so iOS cannot autocorrect, smart-quote, or learn BIP39 words.
private struct MnemonicImportEditor: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .body)
        view.backgroundColor = .clear
        view.textColor = UIColor(DogeTheme.ink)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.keyboardType = .asciiCapable
        view.isSecureTextEntry = false
        if #available(iOS 17.0, *) {
            view.inlinePredictionType = .no
        }
        return view
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text.wrappedValue = textView.text
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(DogeTheme.ink.opacity(configuration.isPressed ? 0.85 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(DogeTheme.card)
            .foregroundStyle(DogeTheme.ink)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DogeTheme.line, lineWidth: 1)
            )
    }
}
