// savannah's release key: Ed25519, the private half only ever on stdin.
//
//   swift scripts/savannah-sign.swift keygen           a new private key (base64) on stdout
//   swift scripts/savannah-sign.swift public < key     its public half (base64)
//   swift scripts/savannah-sign.swift sign FILE SIG < key
//                                                      SIG: FILE's signature
//   swift scripts/savannah-sign.swift verify FILE SIG PUBLIC
//
// The app checks savannah-update.json against the public half compiled into
// Sources/Search/Savannah/SavannahUpdates.swift (see ./savannah.sh release).
import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func privateKey() -> Curve25519.Signing.PrivateKey {
    let text = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard let raw = Data(base64Encoded: text), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    else { fail("no private key on stdin") }
    return key
}

let args = CommandLine.arguments.dropFirst()
switch args.first {
case "keygen":
    print(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString())
case "public":
    print(privateKey().publicKey.rawRepresentation.base64EncodedString())
case "sign":
    let rest = Array(args.dropFirst())
    guard rest.count == 2, let data = FileManager.default.contents(atPath: rest[0]) else { fail("sign FILE SIG") }
    let key = privateKey()
    let signature = try key.signature(for: data)
    guard key.publicKey.isValidSignature(signature, for: data) else { fail("the signature didn't check out") }
    try signature.write(to: URL(fileURLWithPath: rest[1]))
case "verify":
    let rest = Array(args.dropFirst())
    guard rest.count == 3, let data = FileManager.default.contents(atPath: rest[0]),
          let signature = FileManager.default.contents(atPath: rest[1]),
          let raw = Data(base64Encoded: rest[2]),
          let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw)
    else { fail("verify FILE SIG PUBLIC") }
    guard key.isValidSignature(signature, for: data) else { fail("bad signature") }
    print("ok")
default:
    fail("keygen | public | sign FILE SIG | verify FILE SIG PUBLIC")
}
