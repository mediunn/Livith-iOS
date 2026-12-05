# [#355] MD 상세에 예매 복귀 스낵바가 추가된 문제

## 2026-12-06 · MD에서 예매처 복귀 후 관심 공연 동작 노출

진행 중이거나 예정인 공연의 MD 상세에서 예매처를 열고 Livith로 돌아오면, PR의 초기 구현은 ‘콘서트 설정’ 스낵바를 표시한다. 버튼을 누르면 iOS가 관심 공연 추가·해제 API를 호출한다. 기존 iOS의 MD 상세에서는 예매처를 열 수 있고, 예매 화면을 닫으면 MD 상세로 돌아온다. 관심 공연 스낵바는 기존 콘서트 상세에서만 표시했다.

### 원인

예매 링크를 여는 코드를 공유하면서 예매 복귀 후의 스낵바까지 두 화면에 공통으로 적용했다. 기존 MD 상세의 `onTicketSiteReturn` 콜백이 실제로 안내를 띄운다고 판단했지만, 홈과 검색에서 여는 `ConcertCoordinatorView`는 이 콜백을 넘기지 않는다. 코디네이터가 기본값인 빈 클로저를 MD 상세에 전달하므로 예매 화면을 닫아도 스낵바가 생기지 않는다. [기존 MD 화면](../../Projects/Feature/ConcertFeature/Sources/View/MerchandiseDetailView.swift) · [코디네이터](../../Projects/Feature/ConcertFeature/Sources/Coordinator/ConcertCoordinatorView.swift)

### 조치

MD WebView는 예매 링크를 열 때 복귀 안내를 요청하지 않는다. iOS도 콘서트 상세에서 온 예매 요청이고 공연 상태가 진행 중 또는 예정일 때만 복귀 안내를 준비한다. 두 화면 모두 예매처에 접근할 수 있다. [수정한 iOS 처리](../../Projects/Feature/ConcertFeature/Sources/View/ConcertWebPreviewView.swift)

여러 진입점의 코드를 공유할 때는 진입점마다 기존 화면에서 실제로 일어나는 동작을 확인한다. 콜백의 선언부터 호출부의 전달 값과 기본값, 화면 표시, 버튼의 API 호출까지 따라간다. 그 과정에서 발견한 새 화면 동작이나 상태 변경은 구현 범위에 넣기 전에 사용자에게 확인한다.

### 검증

- Chrome 테스트 브리지에서 예정·지난 공연 모두 MD 예매 요청은 전달되고 복귀 안내 요청은 꺼져 있음을 확인했다. 콘서트 상세는 예정 공연에서만 복귀 안내를 요청했다.
- 웹 단위 테스트 24개, 웹 빌드, iOS Debug 빌드가 통과했다.
- 실제 iOS 기기에서 예매처에 다녀온 뒤 스낵바 표시를 비교하는 검증은 남아 있다.

관련 작업은 [이슈 #355](https://github.com/mediunn/Livith-iOS/issues/355), [웹 PR #438](https://github.com/mediunn/Livith-Web/pull/438), [iOS PR #356](https://github.com/mediunn/Livith-iOS/pull/356)에서 추적한다.
