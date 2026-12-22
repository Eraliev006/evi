import SwiftUI

struct SessionGate<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: AuthSession
    let settings: AppSettings
    @ViewBuilder let content: () -> Content
    var body: some View {
        ZStack {
            switch session.phase {
            case .signedIn: content()
            case .signedOut: SignInView(session: session, settings: settings)
            case .restoring:
                VStack(spacing: 16) { ProgressView(); Text("Checking your session…").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(.canvas)
            case .unavailable:
                VStack(spacing: 24) {
                    BalanceMark().fill(.primary).frame(width: 64, height: 64).accessibilityHidden(true)
                    Text("Can't check your session").font(.title2)
                    Text(session.notice ?? "Your login is saved. Try again when Auth is available.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Try again") { Task { await session.retryRestore() } }.buttonStyle(.invertedCapsule)
                    Button("Sign out on this device", role: .destructive) { Task { await session.logout() } }
                    AuthSettingsButton(settings: settings)
                }.padding(32).frame(maxWidth: 424).frame(maxWidth: .infinity, maxHeight: .infinity).background(.canvas)
            }
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.22), value: session.phase)
        .task { await session.restore() }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 520)
        #endif
    }
}

struct SignInView: View {
    let session: AuthSession
    let settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isReturning = false
    @State private var showsForm = false
    @State private var email = ""
    @State private var emailTouched = false
    @State private var nativeEmailFocused = false
    @State private var nativeCodeFocused = false
    @State private var code = ""
    @State private var recipient: String?
    @State private var busy = false
    @State private var message: String?
    @State private var retryAt = Date.distantPast
    @FocusState private var focus: Field?
    init(session: AuthSession, settings: AppSettings, previewCode: Bool = false) {
        self.session = session; self.settings = settings
        _showsForm = State(initialValue: previewCode || ProcessInfo.processInfo.arguments.contains("--auth-preview-email"))
        _recipient = State(initialValue: previewCode ? "you@example.com" : nil)
        _retryAt = State(initialValue: previewCode ? Date().addingTimeInterval(60) : .distantPast)
    }
    private enum Field { case email, code }
    private var validCode: Bool { code.count == 6 && code.utf8.allSatisfy { (48...57).contains($0) } }
    private var validEmail: Bool { AuthFormValidation.emailError(email) == nil }
    private var stage: Int { showsForm ? (recipient == nil ? 1 : 2) : 0 }
    private var screenTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let direction: CGFloat = isReturning ? -1 : 1
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 24 * direction)),
            removal: .opacity.combined(with: .offset(x: -16 * direction)))
    }
    var body: some View {
        welcome
        .authFlowPresentation(isPresented: $showsForm, onDismiss: { focus = nil; nativeEmailFocused = false; nativeCodeFocused = false }) {
            formSheet
                .interactiveDismissDisabled(busy)
                #if os(macOS)
                .frame(width: 440, height: 500)
                #endif
        }
        .tint(.primary)
        .onChange(of: session.revision) { _, _ in recipient = nil; code = ""; message = nil }
        .onChange(of: focus) { old, new in
            if old == .email && new != .email && showsForm && recipient == nil && !busy && (!email.isEmpty || emailTouched) {
                emailTouched = true; message = AuthFormValidation.emailError(email)
            }
        }
        .onChange(of: email) { _, _ in
            if emailTouched { message = AuthFormValidation.emailError(email) }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay(alignment: .topTrailing) {
            AuthSettingsButton(settings: settings).padding(16)
        }
    }

    private var formSheet: some View {
        ZStack {
            Group {
                if recipient != nil { otpForm } else { form }
            }.id(recipient == nil).transition(screenTransition)
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.28, extraBounce: 0), value: recipient == nil)
        .clipped()
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay(alignment: .topLeading) {
            if showsForm {
                Button {
                    nativeEmailFocused = false; nativeCodeFocused = false; focus = nil; isReturning = true
                    if recipient != nil { recipient = nil; code = ""; message = nil }
                    else { showsForm = false }
                } label: {
                    Image(systemName: "arrow.left").frame(width: 40, height: 40)
                        .background(.primary.opacity(0.04), in: .circle)
                }.buttonStyle(.plain).accessibilityLabel("Back").padding(16)
            }
        }
    }

    private var welcome: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        BalanceMark().fill(.primary).frame(width: 32, height: 32)
                        Text("Evi").font(.system(size: 28, weight: .medium))
                    }.padding(.top, 24)
                    Spacer(minLength: 40)
                    BalanceComposition()
                        .frame(width: min(geometry.size.width * 0.72, 320), height: min(geometry.size.height * 0.34, 280))
                        .accessibilityHidden(true)
                    Text("Make room\nfor your ideas.")
                        .font(.system(size: 40, weight: .medium, design: .default))
                        .multilineTextAlignment(.center).lineSpacing(-2)
                        .padding(.top, 24)
                    Spacer(minLength: 48)
                    VStack(spacing: 20) {
                        Button {
                            isReturning = false
                            emailTouched = false; message = nil
                            showsForm = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "envelope")
                                Text("Continue with email").fontWeight(.medium)
                            }.frame(maxWidth: .infinity).padding(.vertical, 12)
                        }.buttonStyle(.invertedCapsule).controlSize(.large)
                        if let notice = session.notice {
                            Text(notice).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                    }.frame(maxWidth: 380).padding(.bottom, 28)
                }.padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }.background(.background)
        }
        #if os(macOS)
        .frame(minHeight: 620)
        #endif
    }

    private var otpForm: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    BalanceMark().fill(.primary).frame(width: 28, height: 28)
                    Text("Evi").font(.system(size: 28, weight: .medium))
                }.padding(.top, 16)
                Spacer(minLength: 24)
                VStack(spacing: 20) {
                    Text("Check your inbox").font(.title2.weight(.semibold))
                    (Text("Enter the six-digit code sent to ").foregroundStyle(.secondary)
                        + Text(recipient ?? "").fontWeight(.semibold))
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    ZStack {
                        HStack(spacing: 8) {
                            ForEach(0..<6, id: \.self) { index in
                                let digits = Array(code)
                                Text(index < digits.count ? String(digits[index]) : " ")
                                    .font(.system(.title2, design: .monospaced))
                                    .frame(maxWidth: .infinity).frame(height: 56)
                                    .background(.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity((nativeCodeFocused || focus == .code) && index == min(code.count, 5) ? 0.55 : 0.12)))
                            }
                        }.accessibilityHidden(true)
                        #if os(iOS)
                        AuthEmailField(text: $code, isFocused: $nativeCodeFocused, onSubmit: verify, isCode: true)
                            .frame(height: 56)
                        #else
                        TextField("", text: $code, prompt: Text(""))
                            .textContentType(.oneTimeCode).focused($focus, equals: .code)
                            .textFieldStyle(.plain).foregroundStyle(.clear).tint(.clear)
                            .accessibilityLabel("Six-digit code").accessibilityIdentifier("auth.code")
                        #endif
                    }.contentShape(Rectangle()).onTapGesture {
                        #if os(iOS)
                        nativeCodeFocused = true
                        #else
                        focus = .code
                        #endif
                    }
                    if let message { Text(message).font(.callout).foregroundStyle(.red).multilineTextAlignment(.center) }
                    Button(action: verify) {
                        HStack { Spacer(); if busy { ProgressView().controlSize(.small) }; Text("Sign in"); Spacer() }
                            .padding(.vertical, 12)
                    }.buttonStyle(.invertedCapsule).disabled(busy || !validCode || session.isLoggingOut)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = max(0, Int(ceil(retryAt.timeIntervalSince(context.date))))
                        Button(remaining > 0 ? "Resend code in \(remaining)s" : "Resend code") { requestCode() }
                            .buttonStyle(.plain).underline().disabled(busy || remaining > 0)
                    }
                    Button("Use another email") { isReturning = true; nativeCodeFocused = false; focus = nil; recipient = nil; code = ""; retryAt = .distantPast; message = nil }
                        .buttonStyle(.plain).foregroundStyle(.secondary).disabled(busy)
                }.frame(maxWidth: 380).padding(.horizontal, 24)
                Spacer(minLength: 24)
                Spacer(minLength: 0).frame(height: geometry.size.height * 0.12)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.background)
        }
        .tint(.primary)
        .onChange(of: code) { _, value in
            let clean = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
            if clean != value { code = clean }
        }
    }

    private var form: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(recipient == nil ? "Your email" : "Check your email")
                            .font(.system(.largeTitle, design: .default, weight: .semibold))
                        Text(recipient.map { "Enter the six-digit code sent to \($0)." } ?? "We'll send you a six-digit sign-in code.")
                            .font(.body).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if recipient == nil {
                            #if os(iOS)
                            AuthEmailField(text: $email,
                                isFocused: Binding(get: { nativeEmailFocused }, set: {
                                    nativeEmailFocused = $0
                                    if !$0 && showsForm && recipient == nil && !busy && (!email.isEmpty || emailTouched) {
                                        emailTouched = true; message = AuthFormValidation.emailError(email)
                                    }
                                }),
                                onSubmit: continueSignIn)
                                .modifier(AuthFieldStyle(isInvalid: emailTouched && !validEmail))
                            #else
                            TextField("Email address", text: $email, prompt: Text("you@example.com").foregroundColor(.secondary))
                                .foregroundColor(.primary).tint(.primary).textContentType(.emailAddress)
                                .focused($focus, equals: .email)
                                #if os(iOS)
                                .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                                #endif
                                .autocorrectionDisabled().submitLabel(.continue).onSubmit(continueSignIn)
                                .modifier(AuthFieldStyle(isInvalid: emailTouched && !validEmail)).accessibilityLabel("Email address")
                                .accessibilityIdentifier("auth.email")
                            #endif
                        } else {
                            TextField("Six-digit code", text: $code, prompt: Text("000000").foregroundColor(.secondary))
                                .foregroundColor(.primary).tint(.primary).textContentType(.oneTimeCode)
                                .focused($focus, equals: .code)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .autocorrectionDisabled().submitLabel(.go).onSubmit { if validCode { verify() } }
                                .modifier(AuthFieldStyle()).font(.system(.title3, design: .monospaced))
                                .accessibilityLabel("Six-digit code").accessibilityIdentifier("auth.code")
                        }
                        if let text = message ?? session.notice {
                            Text(text).font(.callout).foregroundStyle(message != nil ? .red : .secondary)
                                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("auth.message")
                        }
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let remaining = AuthFormValidation.cooldownRemaining(until: retryAt, now: context.date)
                            Button(action: continueSignIn) {
                                HStack {
                                    Spacer()
                                    if busy { ProgressView().controlSize(.small) }
                                    Text(recipient == nil ? (remaining > 0 ? "Send code in \(remaining)s" : "Send code") : "Sign in")
                                        .monospacedDigit()
                                    Spacer()
                                }.frame(maxWidth: .infinity).padding(.vertical, 10)
                            }.buttonStyle(.invertedCapsule)
                                .disabled(busy || session.isLoggingOut || (recipient == nil && remaining > 0))
                                .accessibilityIdentifier("auth.continue")
                        }
                        if recipient != nil {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                let remaining = max(0, Int(ceil(retryAt.timeIntervalSince(context.date))))
                                Button(remaining > 0 ? "Resend code in \(remaining)s" : "Resend code") { requestCode() }
                                    .disabled(busy || remaining > 0)
                            }
                            Button("Use another email") { isReturning = true; nativeCodeFocused = false; focus = nil; recipient = nil; code = ""; retryAt = .distantPast; message = nil }
                                .disabled(busy)
                        }
                    }.textFieldStyle(.plain).buttonStyle(.plain)
                }
                .frame(maxWidth: 380).padding(.horizontal, 24).padding(.top, 72).padding(.bottom, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
            }.background(.background)
        }
        .tint(.primary)
        .onChange(of: code) { _, value in
            let clean = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
            if clean != value { code = clean }
        }
    }
    private func continueSignIn() {
        if recipient == nil {
            emailTouched = true
            guard validEmail else {
                message = AuthFormValidation.emailError(email)
                #if os(iOS)
                nativeEmailFocused = true
                #else
                focus = .email
                #endif
                return
            }
            requestCode()
        } else {
            guard validCode else { message = "Enter the six-digit code from your email."; focus = .code; return }
            verify()
        }
    }
    private func requestCode() {
        guard !busy else { return }
        guard Date() >= retryAt else { return }
        let address = recipient ?? email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let revision = session.revision
        busy = true; message = nil
        Task {
            defer { busy = false }
            do {
                let result = try await session.client().requestCode(email: address)
                guard session.revision == revision else { return }
                isReturning = false; focus = nil; recipient = address; code = ""; retryAt = Date().addingTimeInterval(TimeInterval(result.retryAfter))
            } catch {
                guard session.revision == revision else { return }
                if case AuthClient.AuthError.cooldown(let seconds) = error {
                    retryAt = Date().addingTimeInterval(TimeInterval(seconds)); message = nil; return
                }
                message = explanation(error, verifying: false)
            }
        }
    }
    private func verify() {
        guard !busy, validCode, let recipient else { return }
        busy = true; message = nil
        Task {
            defer { busy = false }
            do { try await session.signIn(email: recipient, code: code) }
            catch is CancellationError { }
            catch { message = explanation(error, verifying: true) }
        }
    }
    private func explanation(_ error: Error, verifying: Bool) -> String {
        AuthFormValidation.message(for: error, verifying: verifying)
    }
}

// A balanced stack of rounded stones echoes the two pieces of the Evi mark.
private struct BalanceComposition: View {
    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            ZStack {
                Ellipse().fill(.primary.opacity(0.035))
                    .frame(width: w * 0.76, height: h * 0.12).offset(y: h * 0.42)
                UnevenRoundedRectangle(topLeadingRadius: w * 0.23, bottomLeadingRadius: 16,
                    bottomTrailingRadius: 16, topTrailingRadius: w * 0.23)
                    .fill(.primary).frame(width: w * 0.53, height: h * 0.38)
                    .rotationEffect(.degrees(4)).offset(x: w * 0.1, y: h * 0.22)
                Capsule().fill(.primary.opacity(0.14))
                    .frame(width: w * 0.78, height: h * 0.23)
                    .rotationEffect(.degrees(-23)).offset(x: -w * 0.04, y: -h * 0.08)
                Capsule().fill(.primary)
                    .frame(width: w * 0.34, height: h * 0.12)
                    .rotationEffect(.degrees(18)).offset(x: -w * 0.13, y: -h * 0.34)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct AuthFieldStyle: ViewModifier {
    var isInvalid = false
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.primary)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .background(.primary.opacity(0.055), in: .capsule)
            .overlay(Capsule().strokeBorder(isInvalid ? Color.red : Color.clear, lineWidth: 1))
    }
}

// Balance, from docs/assets/evi-mark.svg, in its original 100 × 100 coordinates.
struct BalanceMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 7, y: 60))
        p.addCurve(to: CGPoint(x: 25, y: 40), control1: CGPoint(x: 3, y: 52), control2: CGPoint(x: 13, y: 45))
        p.addCurve(to: CGPoint(x: 85, y: 20), control1: CGPoint(x: 46, y: 31), control2: CGPoint(x: 72, y: 21))
        p.addCurve(to: CGPoint(x: 89, y: 35), control1: CGPoint(x: 97, y: 19), control2: CGPoint(x: 98, y: 28))
        p.addCurve(to: CGPoint(x: 20, y: 62), control1: CGPoint(x: 78, y: 43), control2: CGPoint(x: 37, y: 58))
        p.addCurve(to: CGPoint(x: 7, y: 60), control1: CGPoint(x: 13, y: 63.5), control2: CGPoint(x: 8.5, y: 63)); p.closeSubpath()
        p.move(to: CGPoint(x: 39, y: 76))
        p.addCurve(to: CGPoint(x: 64, y: 51), control1: CGPoint(x: 41, y: 63), control2: CGPoint(x: 51, y: 52))
        p.addCurve(to: CGPoint(x: 91, y: 75), control1: CGPoint(x: 78, y: 49), control2: CGPoint(x: 89, y: 61))
        p.addQuadCurve(to: CGPoint(x: 85, y: 81), control: CGPoint(x: 92, y: 81))
        p.addQuadCurve(to: CGPoint(x: 45, y: 81), control: CGPoint(x: 65, y: 82))
        p.addQuadCurve(to: CGPoint(x: 39, y: 76), control: CGPoint(x: 38, y: 81)); p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

private extension View {
    @ViewBuilder func authFlowPresentation<Content: View>(isPresented: Binding<Bool>, onDismiss: @escaping () -> Void,
                                                         @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(uiColor: .systemBackground))
        }
        #else
        sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }
}
