import Foundation

struct WindowReference: Hashable {
    let id: UInt32
    let pid: Int32
}

struct WindowCandidate {
    let reference: WindowReference
    let path: String
    var frame: CGRect? = nil
}
