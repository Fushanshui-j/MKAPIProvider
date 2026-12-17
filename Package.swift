// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MKAPIProvider",
    platforms: [.iOS(.v16)],
    products: [.library(name: "MKAPIProvider", targets: ["MKAPIProvider"])],
    dependencies: [
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.0.0"),
        .package(url: "https://github.com/Moya/Moya.git", from: "15.0.3"),
        .package(url: "https://github.com/ReactiveX/RxSwift.git", from: "6.0.0")
    ],
    targets: [
        .target(name: "MKAPIProvider", dependencies: [
            .product(name: "Moya", package: "Moya"),
            .product(name: "Alamofire", package: "Alamofire"),
            .product(name: "CombineMoya", package: "Moya"),
            .product(name: "RxSwift", package: "RxSwift")
        ])
    ]
)
