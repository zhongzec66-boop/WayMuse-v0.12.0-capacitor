import XCTest
@testable import WayMuseNative

final class SessionRenewalTests: XCTestCase {
    @MainActor
    func testRevokedGuestGetsAReplacementSession() async throws {
        let saved = AccountCredentials(accessToken: "expired", refreshToken: "prior", email: nil)
        let newSession = Data("replacement".utf8)
        let (data, email) = try await SessionRenewal.renew(saved: saved) { token in
            XCTAssertEqual(token, "prior")
            throw ChatFailure.http(401, "invalid_refresh")
        } guest: {
            newSession
        }
        XCTAssertEqual(data, newSession)
        XCTAssertNil(email)
    }

    @MainActor
    func testRevokedEmailSessionPromptsForEmailLogin() async {
        let saved = AccountCredentials(accessToken: "expired", refreshToken: "prior", email: "student@example.com")
        do {
            _ = try await SessionRenewal.renew(saved: saved) { _ in
                throw ChatFailure.http(401, "invalid_refresh")
            } guest: {
                XCTFail("Email sign-in should not switch to a guest account")
                return Data()
            }
            XCTFail("Expected email sign-in to be required")
        } catch SessionRenewal.EmailLoginRequired.rejected {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    @MainActor
    func testTemporaryNetworkFailureDoesNotReplaceGuestSession() async {
        let saved = AccountCredentials(accessToken: "expired", refreshToken: "prior", email: nil)
        do {
            _ = try await SessionRenewal.renew(saved: saved) { _ in
                throw URLError(.timedOut)
            } guest: {
                XCTFail("Temporary errors should not replace the session")
                return Data()
            }
            XCTFail("Expected a timeout")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .timedOut)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
