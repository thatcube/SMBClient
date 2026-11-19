import XCTest
@testable import SMBClient

final class ShareEnumerationTests: XCTestCase {
  private func words(_ values: UInt32...) -> Data {
    values.reduce(into: Data()) { $0 += $1.littleEndian }
  }

  func testShareWithoutComment() throws {
    var stub = words(1, 1, 1, 1, 2, 1, 3, 0, 0)
    stub += words(2, 0, 2) + Data([65, 0, 0, 0])
    stub += words(1, 0, 0)
    let shares = try NetShareEnumResponse(data: stub).shares
    XCTAssertEqual(shares.map(\.name), ["A"])
    XCTAssertEqual(shares.map(\.comment), [""])
    for length in 0..<stub.count {
      XCTAssertThrowsError(try NetShareEnumResponse(data: stub.prefix(length)))
    }
  }

  func testEmptyListAndDeniedEnumeration() throws {
    let empty = words(1, 1, 1, 0, 0, 0, 0)
    XCTAssertTrue(try NetShareEnumResponse(data: empty + words(0)).shares.isEmpty)
    XCTAssertThrowsError(try NetShareEnumResponse(data: empty + words(5))) {
      guard case NetShareEnumResponse.DecodeError.serverStatus(5) = $0 else {
        return XCTFail("Expected access denied")
      }
    }
  }

  func testIncompleteRPCResponseIsRejected() {
    XCTAssertThrowsError(try DCERPC.Response(data: Data()))
    let header = Data([5, 0, 2, 3, 16, 0, 0, 0, 32, 0, 0, 0]) + words(0, 8, 0)
    XCTAssertThrowsError(try DCERPC.Response(data: header))
    XCTAssertEqual(try DCERPC.Response(data: header + words(0, 0)).stub, words(0, 0))
  }
}
