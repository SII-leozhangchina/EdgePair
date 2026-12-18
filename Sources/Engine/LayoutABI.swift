// Declarations only. The executable links to Apple's framework, never this stub.
import Foundation

public struct UniversalControlLink {
  public static func == (a: Self, b: Self) -> Bool { fatalError() }
}
public struct UniversalControlConfiguration {
  public struct GradedLink {
    public var link: UniversalControlLink { fatalError() }
  }
  public init(data: Data) throws { fatalError() }
  public func links() -> [GradedLink] { fatalError() }
  public func merging(_ other: Self) -> Self { fatalError() }
  public func addingLinks(_ links: [UniversalControlLink]) -> Self { fatalError() }

  public func encoded() throws -> Data { fatalError() }
  public var digest: Data { fatalError() }
}

@frozen public struct UniversalControlUUID {
  public var rawValue: uuid_t
  public init(uuid: Foundation.UUID) { fatalError() }
}
@frozen public struct UniversalControlDeviceID {
  public var rawValue: UniversalControlUUID
  public init(uuid: Foundation.UUID) { fatalError() }
  public var uuidValue: Foundation.UUID { fatalError() }
}
@frozen public struct UniversalControlDisplayID {
  public var deviceID: UniversalControlDeviceID
  public var displayUUID: UniversalControlUUID
  public init(deviceID: UniversalControlDeviceID, displayUUID: UniversalControlUUID) {
    fatalError()
  }
}
extension UniversalControlLink {
  public var display1: UniversalControlDisplayID { fatalError() }
  public var display2: UniversalControlDisplayID { fatalError() }
}
