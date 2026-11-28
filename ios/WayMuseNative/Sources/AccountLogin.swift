import SwiftUI

struct AccountLogin: View {
    @EnvironmentObject var session: ChatSession
    @State var expanded = false
    @State private var email = ""
    @State private var code = ""
    @State private var busy = false
    @State private var notice = ""
    var body: some View {
        if let email = session.accountEmail { Text(email) }
        DisclosureGroup("邮箱登录", isExpanded: $expanded) {
            TextField("邮箱", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
            Button("获取验证码") {
                busy = true
                Task { defer { busy = false }
                    do { try await session.requestCode(email.trimmingCharacters(in: .whitespacesAndNewlines)); notice = "请查看邮箱中的验证码" }
                    catch { notice = error.localizedDescription }
                }
            }.disabled(busy || email.isEmpty)
            TextField("六位验证码", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button("登录") {
                busy = true
                Task { defer { busy = false }
                    do { try await session.verifyCode(code, email: email.trimmingCharacters(in: .whitespacesAndNewlines)); code = ""; notice = "已登录" }
                    catch { notice = error.localizedDescription }
                }
            }.disabled(busy || code.count != 6 || session.isSending)
            if !notice.isEmpty { Text(notice).font(.caption) }
        }.onAppear { if email.isEmpty { email = session.accountEmail ?? "" } }
    }
}
