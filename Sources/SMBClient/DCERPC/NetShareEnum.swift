import Foundation

typealias SType = NetShareEnumResponse.ShareInfo1.ShareType

struct NetShareEnum {
  let serverName: WStr
  let shareInfo: ShareInfo
  let preferredMaximumLength: UInt32
  let resumeHandle: UInt32

  init(serverName: String) {
    self.serverName = WStr(value: serverName)
    shareInfo = ShareInfo(
      level: 1,
      shareInfo: WStr(value: "")
    )
    preferredMaximumLength = 0xFFFFFFFF
    resumeHandle = 0
  }

  func encoded() -> Data {
    var data = Data()
    data += serverName.encoded()
    data += shareInfo.encoded()
    data += preferredMaximumLength
    data += resumeHandle

    return data
  }
}

struct ShareInfo {
  let level: UInt32
  let entriesRead: UInt32 = 1
  let shareInfo: WStr

  init(level: UInt32, shareInfo: WStr) {
    self.level = level
    self.shareInfo = shareInfo
  }

  func encoded() -> Data {
    var data = Data()
    data += level
    data += entriesRead
    data += shareInfo.encoded()

    return data
  }
}

struct WStr {
  let referentID: UInt32
  let maxCount: UInt32
  let offset: UInt32
  let actualCount: UInt32
  let value: String
  let valueData: Data
  let terminator: UInt16

  init(value: String) {
    referentID = 1
    let valueData = value.encoded()
    maxCount = UInt32(valueData.count / 2) + 1
    offset = 0
    actualCount = maxCount
    self.value = value
    self.valueData = valueData
    terminator = 0
  }

  func encoded() -> Data {
    var data = Data()
    data += referentID
    data += maxCount

    if valueData.isEmpty {
      data += offset
    } else {
      data += offset
      data += actualCount
      data += valueData
      let padding = Data(count: 4 - data.count % 4)
      data += padding
    }

    return data
  }
}

struct NDRLong {
  let referentID: UInt32
  let value: UInt32

  init(value: UInt32) {
    referentID = 1
    self.value = value
  }

  func encoded() -> Data {
    var data = Data()
    data += referentID
    data += value

    return data
  }
}

struct NetShareEnumResponse {
  enum DecodeError: Error {
    case invalidResponse
    case serverStatus(UInt32)
  }

  let shares: [ShareInfo1]

  init(data: Data) throws {
    let reader = ByteReader(Data(data))
    func word() throws -> UInt32 {
      guard reader.availableBytes >= 4 else { throw DecodeError.invalidResponse }
      return reader.read()
    }
    func string() throws -> String {
      let maximum = try word()
      guard try word() == 0 else { throw DecodeError.invalidResponse }
      let count = try word()
      guard count > 0, count <= maximum, count <= reader.availableBytes / 2 else {
        throw DecodeError.invalidResponse
      }
      let bytes = reader.read(count: Int(count) * 2)
      let padding = (4 - reader.offset % 4) % 4
      guard padding <= reader.availableBytes, bytes.suffix(2) == Data([0, 0]),
            let value = String(data: bytes.dropLast(2), encoding: .utf16LittleEndian) else {
        throw DecodeError.invalidResponse
      }
      _ = reader.read(count: padding)
      return value
    }

    guard try word() == 1, try word() == 1 else { throw DecodeError.invalidResponse }
    var entries: [(UInt32, UInt32, UInt32)] = []
    if try word() != 0 {
      let count = try word()
      if try word() != 0 {
        guard try word() == count, count <= reader.availableBytes / 12 else {
          throw DecodeError.invalidResponse
        }
        for _ in 0..<count {
          entries.append((try word(), try word(), try word()))
        }
      } else if count != 0 {
        throw DecodeError.invalidResponse
      }
    }
    shares = try entries.map { name, type, comment in
      guard name != 0 else { throw DecodeError.invalidResponse }
      return try ShareInfo1(name: string(), type: type, comment: comment == 0 ? "" : string())
    }
    _ = try word() // TotalEntries
    if try word() != 0 { _ = try word() } // Optional resume handle
    let status = try word()
    guard status == 0 else { throw DecodeError.serverStatus(status) }
    guard reader.availableBytes == 0 else { throw DecodeError.invalidResponse }
  }

  struct ShareInfo1 {
    let name: String
    let type: UInt32
    let comment: String

    enum ShareType {
      static let diskTree: UInt32 = 0x00000000
      static let printQueue: UInt32 = 0x00000001
      static let device: UInt32 = 0x00000002
      static let ipc: UInt32 = 0x00000003
      static let clusterFS: UInt32 = 0x02000000
      static let clusterSOFS: UInt32 = 0x04000000
      static let clusterDFS: UInt32 = 0x08000000
      static let special: UInt32 = 0x80000000
      static let temporary: UInt32 = 0x40000000
    }
  }
}
