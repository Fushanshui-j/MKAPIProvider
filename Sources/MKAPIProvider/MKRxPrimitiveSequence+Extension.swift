import Moya
import RxSwift

public extension PrimitiveSequence where Trait == SingleTrait, Element == Moya.Response {
    func mkMapModel<Response: MKAPIResponse>(_ type: Response.Type) -> Single<Response> {
        map { try type.mkDecodeResponse($0) }
    }
}
