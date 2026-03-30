//
//  SecureURLHandlerTests.swift
//  IBBLBTests
//
//  Unit tests for SecureURLHandler URL validation logic.
//

import XCTest
#if canImport(IBBLBAndroid)
@testable import IBBLBAndroid
#else
@testable import IBBLB
#endif

final class SecureURLHandlerTests: XCTestCase {

    // MARK: - Valid URLs

    func testValidate_churchDomain_passes() throws {
        let url = try XCTUnwrap(URL(string: "https://ibblb.org/give"))
        XCTAssertNoThrow(try SecureURLHandler.validateURL(url))
    }

    func testValidate_vercelDomain_passes() throws {
        let url = try XCTUnwrap(URL(string: "https://ibblb-website.vercel.app/api/sermons"))
        XCTAssertNoThrow(try SecureURLHandler.validateURL(url))
    }

    func testValidate_subdomain_passes() throws {
        let url = try XCTUnwrap(URL(string: "https://give.ibblb.org/donate"))
        XCTAssertNoThrow(try SecureURLHandler.validateURL(url))
    }

    // MARK: - Invalid Scheme

    func testValidate_httpScheme_throwsInvalidScheme() throws {
        let url = try XCTUnwrap(URL(string: "http://ibblb.org/give"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .invalidScheme)
        }
    }

    func testValidate_javascriptScheme_throwsInvalidScheme() throws {
        // javascript: URLs must never pass validation
        let url = try XCTUnwrap(URL(string: "javascript:alert(1)"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .invalidScheme)
        }
    }

    func testValidate_fileScheme_throwsInvalidScheme() throws {
        let url = try XCTUnwrap(URL(string: "file:///etc/passwd"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .invalidScheme)
        }
    }

    // MARK: - Untrusted Domain

    func testValidate_externalDomain_throwsUntrustedDomain() throws {
        let url = try XCTUnwrap(URL(string: "https://evil.com/phish"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .untrustedDomain)
        }
    }

    func testValidate_lookalikeDomain_throwsUntrustedDomain() throws {
        // A domain that contains "ibblb.org" but is not actually ibblb.org
        let url = try XCTUnwrap(URL(string: "https://fake-ibblb.org/steal"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .untrustedDomain)
        }
    }

    func testValidate_ibblbOrgSuffix_butDifferentDomain_throwsUntrustedDomain() throws {
        // "notibblb.org" should not match because it doesn't end with ".ibblb.org" or equal "ibblb.org"
        let url = try XCTUnwrap(URL(string: "https://notibblb.org/path"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url)) { error in
            XCTAssertEqual(error as? URLValidationError, .untrustedDomain)
        }
    }

    // MARK: - Custom Trusted Domains

    func testValidate_customTrustedDomain_passes() throws {
        let url = try XCTUnwrap(URL(string: "https://custom-partner.com/donate"))
        XCTAssertNoThrow(try SecureURLHandler.validateURL(url, trustedDomains: ["custom-partner.com"]))
    }

    func testValidate_customTrustedDomain_defaultDomainStillBlocked() throws {
        // When custom domains are provided, default church domains should no longer apply
        let url = try XCTUnwrap(URL(string: "https://ibblb.org/give"))
        XCTAssertThrowsError(try SecureURLHandler.validateURL(url, trustedDomains: ["custom-partner.com"])) { error in
            XCTAssertEqual(error as? URLValidationError, .untrustedDomain)
        }
    }

    // MARK: - User-Facing Error Messages

    func testUserMessage_invalidScheme() {
        XCTAssertFalse(URLValidationError.invalidScheme.userMessage.isEmpty)
    }

    func testUserMessage_untrustedDomain() {
        XCTAssertFalse(URLValidationError.untrustedDomain.userMessage.isEmpty)
    }

    func testUserMessage_missingHost() {
        XCTAssertFalse(URLValidationError.missingHost.userMessage.isEmpty)
    }

    func testUserMessage_malformedURL() {
        XCTAssertFalse(URLValidationError.malformedURL.userMessage.isEmpty)
    }
}
