# [#355] 콘서트 웹뷰의 MD 상세와 외부 링크 연결 — 작업 아카이브

## 결과·범위

[#322](https://github.com/mediunn/Livith-iOS/issues/322)와 [웹 #428](https://github.com/mediunn/Livith-Web/issues/428)의 셋리스트 연결에 이어, [#355](https://github.com/mediunn/Livith-iOS/issues/355)에서 MD 상세와 외부 링크를 연결했다.

- 콘서트의 MD 더 보기에서 기존 웹 MD 본문과 네이티브 내비게이션 바가 있는 별도 화면을 연다. 뒤로 가면 부모 웹뷰의 상태를 유지한다.
- 콘서트와 MD 상세의 예매 및 콘서트의 Instagram·X는 `UIApplication.open`으로 연다. 제보는 앱 내 Safari 화면을 사용한다.
- 일반 웹, Release의 네이티브 경로, 기존 셋리스트 계약, 인증·분석 정책을 유지했다.

## 남긴 결정

| 작업 | 방식 |
|---|---|
| MD 상세 | 기존 Debug 진입점에 `/app/md/:concertId`를 추가한다. 웹 MD 카드와 공개 조회를 공유하고, iOS는 현재 스택에서 별도 웹뷰를 push한다. |
| 외부 링크 | `concertEvents`의 `openExternal`에서 `ticket`, `report`, `instagram`, `twitter` 유형을 전달한다. 신뢰된 메인 프레임의 주소를 검증한다. 제보만 `SafariView`로 표시하고, 다른 링크의 대상 앱이나 브라우저는 iOS가 결정한다. |
| URL 검사 | 예매는 사용자 정보가 없는 HTTP(S) 주소, 제보는 기존 고정 폼, Instagram과 X는 각 서비스의 호스트만 허용한다. |
| 복귀 | 예매 요청에 `canSetInterest`를 담는다. 진행 중·예정 공연에서 예매 링크를 열고 앱이 백그라운드에서 활성 상태로 돌아왔을 때만 안내를 표시한다. 관심 상태가 바뀌면 콘서트 WebView가 다시 조회한다. |

## 검증 결과

| 방법 | 결과 |
|---|---|
| 웹 Vitest와 `npm run build` | 단위 테스트 24개와 웹 빌드 통과 |
| 로컬 Chrome 테스트 브리지 | 콘서트의 외부 링크 4종과 MD 진입, MD 카드 예매 요청을 확인했다. 콘서트·MD 상세에서 공연 상태 5가지의 복귀 안내 조건과 토큰 없는 공개 GET을 확인했다. |
| iOS Debug 빌드와 Swift 입력 검증 | `tuist build Livith-iOS-Dev`와 URL·메시지 15건, 예매 안내 플래그 입력 6건 검증 통과 |
| iOS 시뮬레이터 | 사용자가 콘서트 상세에서 MD 상세로 전환되는 동작을 확인했다. |

## 교훈·규칙 반영

외부 앱에서 돌아온 시점은 링크 열기 성공과 앱의 백그라운드 복귀를 함께 확인한다. 공통 규칙 변경은 없다.

## 미해결·후속 사항

- 로그인한 앱의 실제 서버 요청과 예매 복귀 안내, 제보 화면은 전체 개발을 마친 뒤 QA에서 확인한다.
- Instagram·X 앱 열기는 해당 앱이 설치된 실제 기기에서 확인한다.

## 참조

- 정리한 계획 경로는 `docs/plans/355-concert-detail-navigation.md`다.
