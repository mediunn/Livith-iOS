# [GitHub #322] 콘서트·MD 상세 웹뷰 전환 및 인증 API 브리지 구현 계획

## 배경
- 이슈: https://github.com/mediunn/Livith-iOS/issues/322
- 연계 웹: https://github.com/mediunn/Livith-Web/issues/428
- 기준: `feat/webview` / `4368c0ad424ed2cdcbbea732224271a414a68985` (로컬 머지 `b8011e93`).
- 작업 브랜치: `feat/#322-concert-detail-webview`. 원격 기준과 로컬 기준이 같은 상태에서 생성했다.
- 사용자가 이번 작업 기준을 feat/webview로 지정했으므로 develop에서 분기하지 않는다. 이 작업은 앞선 #320과 같은 GitHub 이슈 체계로 진행하며 Linear 키를 새로 부여하지 않는다. 계획 파일의 LIVD-322 접두사는 기존 docs/templates의 파일명 규칙을 따르며 참조 이슈는 GitHub #322다.
- 현재 ConcertCoordinatorView는 네이티브 ConcertView를 표시한다. 셋리스트는 Debug에서만 웹뷰, 노래 상세는 기존 네이티브 화면이다.

## 목표
- 기존 셋리스트 상세와 같이 기존 웹 콘서트·MD 상세를 웹뷰 본문으로 표시하고, 네비바와 화면 전환은 iOS가 맡는다.
- 기존 네이티브 댓글 입력·확인/신고 모달·토스트·스낵바·외부 링크·셋리스트 이동을 유지하며 인증 작업 결과를 웹에 전달한다.
- 콘서트 상세·MD 상세·셋리스트 상세는 각각 네이티브 화면이다. 웹 콘텐츠를 쓰는 각 화면은 자체 웹뷰와 네이티브 네비바를 가진다. 하위 화면 이동과 복귀에는 웹뷰 히스토리를 사용하지 않는다.
- Release의 기존 화면과 도메인/네트워크 호출자를 보존한다.

## 권한·범위
- 공연 본문 공개 조회는 웹뷰가 토큰과 쿠키 없이 서버에 직접 요청한다. 토큰이 필요한 관심 공연과 댓글 요청만 iOS의 기존 인증 계층에서 처리하고 웹뷰에는 결과만 전달한다. 개별 관심 POST/DELETE를 사용하고 댓글의 isMine은 앱에서 계산한다.
- 입력창은 키보드 상단에 붙고 웹의 community 탭에서만 표시한다. 목록·개수는 웹에서 담당한다.
- 팝업/모달/바텀시트/토스트/스낵바는 네이티브다. 예매·제보 링크는 기존 앱 방식, 예매 복귀 안내도 기존 조건을 유지한다.
- API 왕복은 WKScriptMessageHandlerWithReply, 앱 시작 알림은 별도 이벤트, 분석은 기존 네이티브 Amplitude를 사용한다.
- 이번 범위 밖: Android, Release 전환, 새 외부 의존성, 토큰 저장/갱신 정책 변경, 캘린더/셋리스트 브리지 교체, 중첩 NavigationStack.
- 로컬 검증은 웹 #428을 5173번 포트에 실행한 뒤 Debug 시뮬레이터에서 `-LivithConcertWebViewPreview` 실행 인자로 활성화한다. 기존 연결을 통해 웹의 공용 콘서트 상세 UI를 표시한다. 플래그 없는 Debug와 Release는 기존 화면을 쓴다.
- 이 첫 연결은 `ready`의 공연·탭·섹션과 `setHeader`만 처리한다. 인증 API를 열지 않으므로 `apiTimeoutMs`는 후속 인증 작업에 남긴다. 관심·댓글·MD 화면 전환 및 분석은 이 구현으로 완료 처리하지 않는다.

## 작업 항목
- [ ] 1. 공동 브리지 계약과 실제 timeout·오류 변환 경계를 확인한다.
  - 양쪽 action/이벤트/타입을 대조하고 URLSession 및 인증 갱신의 유효 대기 예산을 확인한다.
  - 설정 파일 본문은 읽지 않고 기존 WEB_BASE_URL 주입 경로와 출처 검증을 재사용한다.
- [ ] 2. 개별 관심 공연 해제 경로를 TDD로 추가한다.
  - HomeAPI.updateInterestedConcert는 이미 개별 POST를 제공하므로 재사용한다.
  - 기존 deleteInterestedConcert()는 ID 없는 DELETE /users/interest-concert이므로 호출 의미를 변경하지 않는다.
  - 별도 개별 해제 API와 UserRepository 메서드를 추가하는 안: removeInterestedConcert(id:) → DELETE /users/interest-concert/{id}. 기존 메서드/호출자/Mock은 보존하고 프로토콜 추가에 필요한 Mock 구현만 보완한다.
  - API 경로·인증·성공/오류 및 목록 전체 PUT 미호출을 검증한다. 추가/해제 후 관심 여부 조회 및 홈 복귀 재조회로 상태를 동기화한다.
- [ ] 3. ConcertFeature의 브리지 상태·입력 검증·응답 변환을 테스트 가능하게 구현한다.
  - View/Coordinator에서 Repository를 직접 호출하지 않고 Store의 send → Task → 내부 Intent → State 흐름을 따른다.
  - 기존 UserRepository/CommentRepository를 주입받고 Feature가 Data/네트워크 DTO에 의존하지 않게 한다.
  - 댓글 사용자 조회와 댓글 조회가 경쟁하지 않게 조합한다. 사용자 확인 실패를 isMine=false로 일괄 변환하지 않고 조회 오류로 처리한다.
  - API 결과와 네이티브 UI 상태만 관리하며 웹 목록을 불필요하게 이중 소유하지 않는다. CommunityStore 재사용 시 자동 fetchComments 등 중복 요청을 막는 범위로만 조정한다.
- [ ] 4. Debug용 콘서트·MD 웹뷰와 기존 coordinator/route를 연결한다.
  - MD·셋리스트 이동 요청은 웹에서 이벤트로 알리고, 앱이 같은 부모 NavigationStack에 독립 목적지를 push한다. 부모 WKWebView를 하위 페이지 URL로 이동시키지 않는다.
  - 네이티브 네비바의 뒤로 가기와 시스템 뒤로 스와이프는 현재 목적지를 pop한다. WKWebView.goBack이나 웹 라우터 히스토리를 호출하지 않는다.
  - 하위 화면을 push/pop해도 부모 WKWebView 인스턴스와 탭·스크롤을 유지한다.
  - 제목 로딩 전/실패 시에도 네이티브 뒤로 가기를 사용할 수 있게 하고 기존 제목 표시 규칙을 적용한다.
  - 기존 셋리스트 상세에서 쓰는 `LivithNavigationView`를 적용하고 웹 콘서트 상세의 포스터·탭·본문이 같은 공연의 일반 웹 화면과 일치하는지 확인한다.
  - 최초 탭/섹션은 ready에 전달하고 자식 화면 복귀 시 기존 초기값을 다시 적용하지 않는다.
  - Release는 기존 ConcertView/MerchandiseDetailView/셋리스트 네이티브 목적지를 유지한다.
- [ ] 5. 기존 네이티브 댓글 입력창·모달·안내를 연결한다.
  - selectTab 이벤트로 입력창 표시를 동기화하고 키보드 safe area가 적용되는 네이티브 레이아웃 안에 웹뷰와 입력창을 배치한다.
  - 입력창까지 keyboard safe area를 무시하거나 웹/앱에서 하단 높이를 이중 보정하지 않는다. 기존 400자/15줄 검증과 중복 등록 방지를 유지한다.
  - 작성 성공 시 입력 초기화·네이티브 안내·commentCreated 전달, 실패 시 기존 입력 보존.
  - deleteComment/reportComment는 네이티브 확인/사유 입력 후 API 실행, 취소는 cancelled. popup 대기시간과 API 실행 timeout을 분리한다.
- [ ] 6. 수명·보안·외부 링크·분석 이벤트를 연결한다.
  - 설정된 출처의 메인 프레임만 수락한다. 현재 화면 concertId, action, 입력 타입·범위를 검사하고 임의 URL/API 요청을 차단한다.
  - 외부 URL의 스킴/호스트 허용 기준은 기존 앱 처리 정책에서 가져오고 원문 메시지/토큰을 로그에 남기지 않는다.
  - 종료 시 Task/스크립트 핸들러/reply를 정리하며 자식 push와 최종 종료를 구분한다.
  - 웹의 허용된 이벤트만 기존 Amplitude 태그로 매핑하고 네이티브 UI에서 이미 기록한 이벤트를 중복 기록하지 않는다.
- [ ] 7. 계층별 테스트·Debug/Release 빌드·실기기 웹 통합 검증을 수행한다.
  - 계획 확인 뒤에 테스트를 먼저 작성하고 실행 실패를 확인한 후 해당 로직을 구현한다.

## 영향 범위
- `Projects/ConcertFeature/Sources/Coordinator/ConcertCoordinatorView.swift`, `ConcertRoute.swift`.
- ConcertFeature 내부 웹뷰 View/Store/브리지 모델·파서·웹 데이터 매퍼 및 검증 테스트.
- `Projects/ConcertFeature/Sources/View/Subview/CommentInputView.swift`, 기존 CommunityStore/모달 구성은 필요한 연결 범위에서 재사용한다.
- `Projects/Domain/Sources/Repository/UserRepository.swift`, `Projects/Data/UserData/Sources/Repository/UserRepositoryImpl.swift`, `Projects/LivithNetworking/Sources/API/HomeAPI.swift`.
- 새 Repository 요구사항을 구현하는 기존 테스트 Mock, 관심 API/Repository 검증.
- WEB_BASE_URL 앱 조립/주입은 필요 시 최소 확장. xcconfig·GoogleService-Info.plist 본문은 읽거나 수정하지 않는다.
- HomeFeature 등 다른 화면의 갱신은 기존 재조회 경로를 먼저 확인하고 기존 방식으로 연결한다.

## 기술 결정
| 결정 사항 | 선택지 | 결정안 | 근거 |
|---|---|---|---|
| Feature API 접근 | NetworkClient 직접 / Repository | 기존 Repository | 아키텍처 의존 방향 유지 |
| 개별 해제 | 기존 ID 없는 API 변경 / 새 ID 메서드 | 새 메서드 추가 | 기존 호출자 의미 보존 |
| 웹뷰 설정 | 새 설정 키 / 기존 WEB_BASE_URL | 기존 주입 재사용 | 설정·비밀값 변경 최소화 |
| 브리지 위치 | 공통 프레임워크 / ConcertFeature 내부 | Feature 내부 | 현재 한 도메인에 필요한 범위 |
| 테스트 타깃 | 수동 대체 / 필요한 타깃 추가 | ConcertFeatureTests 추가안 | 현재 타깃 없음, Store·Mapper는 TDD 예외가 아님 |
| 적용 | 전체 전환 / Debug 분기 | Debug 분기 | 사용자 결정 |
| 화면 스택 | 같은 웹뷰의 히스토리 / 네이티브 화면 | 같은 부모 NavigationStack의 독립 목적지 | 각 페이지에 네이티브 네비바를 유지하고 push/pop으로 이동 |

### 두 저장소가 함께 검토할 브리지 계약안
아래 채널·필드 이름은 이번 계획의 구체안이다. 합의한 동작은 유지하며 구현 전에 양쪽 계획을 함께 확인한다.

- 응답 지원 채널: `concertBridge` (`WKScriptMessageHandlerWithReply`).
- 응답 없는 웹 → 앱 채널: `concertEvents` (`WKScriptMessageHandler`).
- 앱 → 웹 알림: `window.dispatchEvent(new CustomEvent("livith:concert", { detail: { event, payload } }))`.
- 요청: `{ action, payload }`. 별도 requestId나 대기 요청 사전은 만들지 않는다.
- 응답: `{ status: "success", data? }` / `{ status: "error", error: { code } }` / `{ status: "cancelled" }`.
- 웹의 네이티브 호출과 이벤트 구독은 `src/shared/lib/webview/concertBridge.ts` 한곳에 둔다. UI에서 WebKit을 직접 호출하지 않는다.
- 숫자 ID는 양의 안전한 정수, 제목은 기존 셋리스트 기준 최대 500자, 커서는 null 또는 정해진 두 필드만 허용한다.
- 기능 지원 핸들러가 있는 앱에서만 웹뷰 동작을 적용한다. 일반 웹과 기존 셋리스트 핸들러는 그대로 유지한다.

| 방향 / 작업 | 입력 | 성공 데이터 / 효과 |
|---|---|---|
| 요청 `ready` | 빈 객체 | `{ concertId, initialTab, initialSection, apiTimeoutMs }`; 이벤트 구독 후 호출 |
| 요청 `getInterest` | `{ concertId }` | `{ isInterested: boolean }` |
| 요청 `addInterest` / `removeInterest` | `{ concertId }` | 개별 POST/DELETE 완료 후 `{ isInterested }` |
| 요청 `getComments` | `{ concertId, cursor: { createdAt, id } \| null, size }` | `{ data: Comment[], cursor: Cursor \| null, totalCount }`; 기본 size 15 |
| 요청 `deleteComment` | `{ concertId, commentId }` | 네이티브 확인 → API 실행 → 성공; 확인 취소는 cancelled |
| 요청 `reportComment` | `{ concertId, commentId }` | 네이티브 사유 입력 → API 실행 → 성공; 취소는 cancelled |
| 이벤트 `setHeader` | `{ title }` | 네이티브 제목 갱신 |
| 이벤트 `selectTab` | `{ tab }` | community일 때만 네이티브 입력창 표시 |
| 이벤트 `openMD` | `{ concertId }` | MD 웹뷰 push |
| 이벤트 `openSetlist` | `{ concertId, setlistId }` | 기존 셋리스트 웹뷰 push |
| 이벤트 `openExternal` | `{ kind: "ticket" \| "report", url }` | 검증 후 기존 외부 링크 처리 |
| 이벤트 `track` | `{ name, properties? }` | 허용된 기존 Amplitude 태그로 매핑 |
| 이벤트 `showNotice` | `{ code }` | 웹 로컬 오류 안내 등 허용된 코드만 기존 네이티브 토스트로 표시 |
| 앱 알림 `commentCreated` | `{ concertId }` | 웹 댓글 쿼리 무효화·재조회 |
| 앱 알림 `resume` | `{ concertId }` | 자식 화면 복귀/전면 복귀 시 관심·댓글 상태 재확인 |

`Comment`는 `{ id, nickname, content, createdAt, isMine }`을 기본으로 한다. createdAt은 ISO 8601 문자열, cursor의 createdAt은 서버 원문 문자열을 그대로 보존한다. 사용자 ID·토큰을 추가 전달하지 않는다. 댓글 작성은 웹 요청 작업으로 만들지 않고 네이티브 입력창에서 수행한다.

`initialTab`은 `artistDetail | concertInfo | setlist | community`, `initialSection`은 `schedule | concertInfo | merchandise | null`로 기존 iOS 의미를 유지한다. 앱 전용 경로는 기존 `/app/setlist` 패턴을 따라 `/app/concert/:concertId`, `/app/md/:concertId`를 추가하고 기존 페이지를 재사용한다. 초기 상태는 URL 토큰이나 React Router location.state 대신 ready 응답으로 전달한다.

### 오류·대기·수명
- 오류 코드: `NETWORK_ERROR`, `UNAUTHORIZED`, `INVALID_REQUEST`, `SERVER_ERROR`, `UNKNOWN_ERROR`, `TIMEOUT`, `BUSY`. 권한 거부와 인증 만료는 구분하고 오류 원문은 웹에 노출하지 않는다.
- 기존 CommentErrorMapper는 timeout을 noConnection, unauthorized/forbidden을 forbidden으로 합친다. 기존 인증 계층의 만료 처리와 도메인 오류가 제공하는 정보 범위에서 매핑한다. 구분할 수 없는 오류를 임의로 UNAUTHORIZED로 처리하지 않고, 정확한 분리에 계약 변경이 필요하면 확인한다.
- 네트워크는 현재 URLSession 기본 설정을 사용하며 명시적인 timeoutInterval 재정의는 확인되지 않았다. 구현 첫 단계에서 유효 요청 시간과 인증 갱신을 포함한 대기 예산을 확인해 apiTimeoutMs로 전달한다. 이번 계획에서 임의의 30초 상수를 확정하지 않는다.
- 순수 API 요청만 웹 대기 제한을 둔다. 삭제/신고는 팝업 대기를 포함하므로 전체 Promise에 같은 타이머를 걸지 않는다. 사용자 확정 이후 앱의 API 제한 시간을 적용하며 종료/취소 시 응답을 정리한다.
- 팝업은 한 번에 하나만 표시하고 중복 요청은 BUSY로 종료한다. 대기 중 버튼 비활성화, reply는 호출당 한 번만 완료한다.
- 변경 요청은 자동 재시도하지 않는다. timeout 후 상태 조회 실패 시 성공으로 추정하거나 반대 변경을 즉시 허용하지 않는다. 실제 진행 중인 변경이 끝날 때까지 앱의 중복 실행 방지도 유지한다.
- 타임아웃 뒤의 늦은 결과는 웹의 해당 대기 상태를 덮어쓰지 않는다. 화면 세션별 활성 여부와 해제 처리를 사용하고 별도 requestId를 도입하지 않는다.
- API 실패 토스트는 앱이 한 번만 표시한다. cancelled는 오류 안내를 하지 않는다. 웹은 본문 오류·재시도를 담당하고 로컬 브리지 오류 안내만 showNotice로 요청한다.
- 종료 시 Task 취소·핸들러/리스너 해제·미완료 reply 정리. 자식 화면 push는 웹뷰 폐기가 아니므로 부모 웹뷰와 스크롤을 보존하고, pop/최종 종료와 구분한다.

## 주의 사항
- 현재 ConcertFeature/Project.swift에는 framework만 있고 unitTests 타깃은 없다. 브리지 Store/Mapper 검증을 위해 필요한 테스트 타깃 추가를 이 계획의 검토 대상으로 포함한다. SDK delegate의 순수 연결은 TDD 예외 대상이어도 상태/검증 로직 전체를 예외로 처리하지 않는다.
- Data의 테스트 타깃은 `Projects/Data/Project.swift`에 이미 정의되어 있고 LivithNetworkingTests도 있다.
- WKScriptMessageHandlerWithReply가 제공하는 호출 연결과 앱 수명 정리는 별개다. 종료 시 한 번만 응답을 완료하고 취소된 Task가 나중에 UI를 바꾸지 않도록 한다.
- 일괄 관심 변경 API는 이 웹뷰 흐름에서 호출하지 않는다. Release·다른 화면의 일괄 갱신 동작은 이번에 전환하지 않는다.
- 기존 인증 갱신 후 재전송은 유지하되 변경 timeout에 대한 브리지/Store의 추가 자동 재시도는 넣지 않는다.
- 기존 디버그 분석 전송 비활성화를 바꾸지 않는다. 수신/태그 매핑 통과와 실제 서버 수집은 별도 결과다.
- 도메인에서 합쳐진 오류를 분리하려고 전체 네트워크/오류 모델을 재설계하지 않는다. 계약 확장이 필요하면 구현 전 확인한다.
- 브랜치 생성·계획 작성은 완료됐지만 아래 테스트·빌드·실기기 검증은 아직 수행하지 않았다.

## 첫 로컬 연결의 검증

- `tuist generate --no-open`과 `Livith-iOS-Dev` Debug 시뮬레이터 빌드, ConcertFeature Release 시뮬레이터 빌드가 통과했다.
- 로컬 Web #428을 5173번 포트에 띄우고 `Livith-iOS-Dev`의 Run 실행 인자에 `-LivithConcertWebViewPreview`를 추가한다. 로그인 후 공연에 진입해 네이티브 뒤로 가기와 초기 탭·섹션을 확인한다.
- 로그인한 앱의 화면을 직접 열어 핸드셰이크·웹 스크롤·뒤로 스와이프를 검증한 것은 아니다. 인증 작업은 아직 연결하지 않았다.

## 기존 웹 화면 연결 검증

- `tuist build ConcertFeature`가 성공했다. 콘서트 웹뷰는 기존 셋리스트 상세와 같은 `LivithNavigationView`를 사용한다.
- 모바일 크기의 Chrome에서 테스트 응답으로 콘서트 상세의 공용 본문을 확인했다. 사용자가 iOS 시뮬레이터에서 뒤로 가기, 상단 탭 고정, 제목, 초기 탭·섹션을 확인했다.

## 댓글 조회 연결

- 현재 Debug 시뮬레이터 웹뷰의 메인 프레임과 공연 ID를 검증한 뒤 `getComments` 요청만 처리한다. 기본 페이지 크기는 15이며 1~15까지 허용한다.
- 기존 UserRepository와 CommentRepository로 조회하고 본인 댓글 여부를 앱에서 계산한다. 웹에는 댓글 표시 데이터와 커서만 전달한다.
- 한 번에 한 페이지를 요청하고 화면 종료 시 요청과 응답 대기를 정리한다. 독립적인 웹 타임아웃은 네이티브 인증 갱신을 포함한 예산이 확정된 뒤 추가한다.
- `tuist build ConcertFeature`와 `tuist build Livith-iOS-Dev`가 통과했다. Swift로 공연 ID 불일치, 잘못된 페이지 크기·커서 거부와 정상 커서 원문 보존을 확인했다.

## 댓글 삭제·신고 연결

- 현재 공연에서 조회한 댓글만 처리한다. iOS가 계산한 소유 정보로 본인 댓글의 삭제와 다른 사람 댓글의 신고를 구분하고, 기존 네이티브 모달에서 사용자가 확인한 뒤 Repository를 호출한다.
- 모달 취소나 화면 종료 시 응답을 정리한다. 확인 모달과 요청은 한 번에 하나만 진행하고 결과 안내는 iOS에서 표시한다.
- 시뮬레이터 확인에는 실제 삭제·신고 요청을 차단하는 로컬 목 댓글을 사용했다.
- `tuist build Livith-iOS-Dev`가 통과했다. 목 응답으로 웹의 버튼과 목록 갱신을 확인했다. 사용자가 iOS 시뮬레이터에서 내 댓글의 삭제 모달, 다른 사람 댓글의 신고 모달, WebView 하단 배치를 확인했다.
- [ ] 후속 QA에서 로그인한 iOS 앱으로 실제 서버의 댓글 조회·페이지네이션, 본인 댓글 삭제, 다른 사람 댓글 신고, 처리 후 목록 갱신을 확인한다.

## 댓글 입력창과 작성 연결

- 웹이 전달한 선택 탭이 소통·댓글일 때 기존 iOS 댓글 입력창을 WebView 아래에 표시한다. 입력창은 화면 하단과 키보드 안전 영역을 적용한다.
- 기존 CommunityStore의 등록 요청과 400자·15줄 제한을 사용한다. 작성 중 중복 등록을 막고, 실패하면 입력을 보존한다. 성공하면 입력을 비우고 `commentCreated` 이벤트를 보내 웹 목록을 갱신한다.
- `tuist build Livith-iOS-Dev`가 통과했다. 사용자가 iPhone 17 시뮬레이터에서 댓글 입력창과 등록 실패 안내를 확인했다. 이 확인에는 실제 등록을 차단하는 로컬 목 댓글을 사용했다.
- [ ] 후속 QA에서 탭에 따른 입력창 표시·숨김, 키보드 위치, 실제 서버 작성과 작성 후 목록 갱신을 확인한다.

## 검증 방법
- [ ] 명령: Swift 파일/타깃 추가 후 `tuist generate --no-open`, 이어서 `xcodebuild -list -workspace Livith-iOS.xcworkspace`.
- [ ] 기대 신호: 변경 타깃 생성과 테스트 action 확인. Tuist 명령은 순차 실행.
- [ ] 실제 결과: 미실행.
- [ ] 명령: `xcodebuild -showdestinations -workspace Livith-iOS.xcworkspace -scheme <확인한 scheme>`.
- [ ] 기대 신호: 사용 가능한 destination 이름/OS를 확인한다.
- [ ] 실제 결과: 미실행.
- [ ] 명령: `xcodebuild test -workspace Livith-iOS.xcworkspace -scheme <확인한 scheme> -destination '<확인한 destination>' -only-testing:<테스트 타깃>/<스위트>`.
- [ ] 기대 신호: 현재 TDD 사이클의 ConcertFeature Store/브리지 Mapper, UserData 개별 변경, LivithNetworking HomeAPI 스위트와 관련 보호 테스트만 실행한다. Swift Testing 로그/xcresult로 실제 실행 건수를 확인한다.
- [ ] 실제 결과: 미실행. 스위트 이름은 추가 시 확정하고 명령을 구체화한다.
- [ ] 명령: `tuist build ConcertFeature`, 앱 Debug/Release scheme은 확인 후 `tuist build --help`에 맞춰 순차 빌드.
- [ ] 기대 신호: Feature와 앱 Debug/Release 컴파일 성공. 테스트 실행 실패 시에도 생산 코드 빌드를 별도로 확인한다.
- [ ] 실제 결과: 미실행.
- [ ] 수동: Debug 홈·검색·딥링크 초기 탭/섹션, MD/셋리스트 push/pop, 노래 네이티브 이동, 댓글 페이지네이션/본인구분/등록/삭제/신고/취소, 예매 복귀, 관심 개별 변경, 네트워크 오류/timeout/종료/복귀를 웹과 함께 검증한다.
- [ ] 기대 신호: MD·셋리스트는 각각 네이티브 네비바가 있는 새 화면으로 push된다. 뒤로 버튼·스와이프 시 pop되고 부모 웹뷰의 URL·탭·스크롤이 유지된다. 웹뷰 히스토리에 의존하지 않는다.
- [ ] 기대 신호: 입력창이 키보드 상단에 붙고 본문 가림·이중 하단 여백 없음. 네비바/모달/안내/분석 중복 없음. Release 기존 화면 유지.
- [ ] 실제 결과: 미실행. Vercel 배포 보호·앱 로그인·실제 UI 검증을 구분한다.

## 컴파운딩 (아카이브 전)
- [ ] 교훈 분류 완료
- rules 반영 (기본 승격 규칙): 구현 후 판단.
- 분리 확인 제안 (architecture / security): 필요 시 별도 제안하며 이번 계획으로 전역 규칙을 변경하지 않는다.
- archive만 유지: 공동 계약, Debug 적용 범위, 통합 검증 결과.
- 반영 없음 / 사유: 계획 작성 단계.

## 검토 상태
- 기존 웹 UI 재사용과 공개·인증 요청의 처리 경계를 확인했다. 첫 수정은 기존 iOS 웹뷰 연결에 공용 콘서트 상세 UI를 표시하는 범위다.
- 인증 연동 전에 세부 계약, 개별 해제 Repository 메서드, 상태 로직 검증용 ConcertFeatureTests를 확인한다.
