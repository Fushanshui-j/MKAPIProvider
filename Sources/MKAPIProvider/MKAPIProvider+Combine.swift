import Foundation
import Combine
import Moya
#if SWIFT_PACKAGE
import CombineMoya
#endif

public extension MKAPIProvider {
    func requestPublisher<Response: MKAPIResponse>(
        _ type: Response.Type,
        target: Target,
        callbackQueue: DispatchQueue? = nil
    ) -> AnyPublisher<Response, MoyaError> {
        requestPublisher(target, callbackQueue: callbackQueue)
            .tryMap { try type.mkDecodeResponse($0) }
            .mapError { $0 as? MoyaError ?? .underlying($0, nil) }
            .eraseToAnyPublisher()
    }
}
