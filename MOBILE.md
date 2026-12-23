# 客戶名單總表 7.1 手機測試版

這個分支提供 iPhone、iPad 及 Android 工程。原網頁版繼續使用同一個 Supabase 專案，無須匯入客戶、保單或送禮資料。測試時請用獨立測試帳號與虛構名單。若使用既有帳號，連線操作及待同步項目會更新同一份雲端資料。

## 7.1 版更新

- 首頁標題旁顯示姓名、員工編號與登入字號，空白時分別顯示欄名。在設定中修改，保留原本的裝置解鎖與待同步資料管理。
- 成交客戶依紅、黃、綠燈排序。點進客戶後可展開基本資料，直接修改後儲存。保單管理、成交轉增員兩個按鈕等寬等高。
- 從客戶詳情進入保單可沿用同帳號、同客戶 30 秒內剛讀取的保單。資料異動後重新讀取，亦可按右上角重新整理。此加速功能只使用當前畫面已取得的內容，沒有把保單另存到裝置。
- 保單卡顯示主約保額、保費、附約筆數與合計。新保單的適用商品可按投保條件試算，附約分開編輯，並區分本期與次年保費。實際保費仍依正式保單和繳費通知核對。
- 家庭級距與客戶送禮採用單列左右滑動選單，黑鑽級使用黑金卡片。

## 安裝與使用

| 測試檔 | 用途 |
| --- | --- |
| iOS-simulator | 在 Mac 的 Xcode 模擬器中開啟。解壓縮到看到 Runner.app，啟動 iPhone 或 iPad 模擬器，把 Runner.app 拖進去。 |
| iOS-device-unsigned | iOS 15 以上的未簽署真機建置。無法直接在 iPhone 安裝，個人測試請照下方步驟簽署。 |
| iOS-screens | iPhone、iPad 模擬器登入畫面及虛構資料的首頁、客戶、詳情、保單與家庭級距。 |
| Android-preview | 安裝解壓縮後的 app-debug.apk，只供測試。與正式版使用不同的應用程式識別碼。 |

[GitHub Actions](https://github.com/SN811224/project9grid-app/actions/workflows/mobile-preview.yml) 每次建置保存檔案 14 天。下載後如還有一層 ZIP，請再次解壓縮。不同批次的 Android 測試簽章可能不同，換版前請先確認待同步為 0，避免移除程式後遺失尚未送出的紀錄。

### 用自己的 Mac 與 iPhone 或 iPad 測試

1. 在 Mac 安裝 Xcode 與 Flutter 3.50.3，完成 Xcode 初次設定，執行 `flutter doctor` 檢查環境。打開 Xcode 的 Settings → Accounts，登入自己的 Apple 帳號。
2. 下載此分支，在專案根目錄依序執行下面三個指令。
3. 在 Xcode 左側選 Runner 專案，再選 TARGETS → Runner → Signing & Capabilities，勾選 Automatically manage signing，Team 選自己的 Personal Team。若識別碼已被註冊，請把 Bundle Identifier 調整成自己專用的唯一值。
4. 用傳輸線連接自己的裝置，依系統提示信任 Mac 並開啟開發者模式。在 Xcode 上方選該裝置並按 Run。個人測試簽署有時效，到期後請從同一個專案重新簽署。
5. 實測速度時，先用 `flutter devices` 查看裝置識別碼，接著用 `flutter run --release -d 裝置識別碼`。請勿用模擬器或 Android 除錯版推算真機速度。

```bash
flutter pub get
flutter build ios --config-only --no-codesign
open ios/Runner.xcworkspace
```

[Apple 會員資格說明](https://developer.apple.com/tw/support/compare-memberships/) · [Flutter iOS 開發環境](https://docs.flutter.dev/platform-integration/ios/setup)

## 操作重點

- 登入可沿用原有信箱與密碼。註冊及忘記密碼會開啟原網頁，請用同一瀏覽器完成信件驗證，再回到 App 登入。
- iPhone 使用底部選單。iPad 可用寬度達 760 時使用側欄，縮小分割畫面後切回底部選單。
- 首頁 → 設定 → 本機解鎖保護。啟用後支援 Face ID、指紋或裝置密碼。離開 1 分鐘或閒置 5 分鐘會上鎖。切到背景時會遮住畫面。
- 首次登入與首次讀取各頁需要網路。已登入時，首頁、客戶、經營、增員、九宮格總覽及看過的經營歷程可先顯示 7 天內的本機快照。看到「裝置暫存」表示資料尚未更新，點「重新整理」可再讀取。
- 經營 → 選擇已有的對象 → 新增經營紀錄。紀錄先存到裝置，再嘗試同步。未收到雲端確認前，顯示「待同步」並可點開查閱。保持 App 在前景會每分鐘檢查，回到 App 或手動按「重試」也會再傳。完成後才能修改或刪除。保單、送禮、其他新增及編輯仍需連網。
- 設定中可查看待同步內容。清除快照或登出仍保留待同步紀錄，要用原帳號接續同步。請勿在有待同步資料時刪除 App、清除裝置資料或換機。
- 登入憑證與加密金鑰使用系統安全儲存，名單和待上傳紀錄使用分帳號的 AES-GCM 加密。本機快照供短期查閱。請另外保留正式雲端備份。

## 驗證與發佈範圍

自動化測試使用模擬資料與攔截的測試請求。建置流程先啟動正常登入畫面，再以分開編譯的模擬器入口顯示虛構示例。示範請求只經由記憶體內的測試客戶端處理。提供下載的真機、模擬器及 Android 版本均採用正常登入流程。驗證流程包括名單分頁、跨帳號隔離、離線重試、資料去重、畫面尺寸切換、背景遮罩與登入錯誤提示。

```bash
dart analyze lib test
dart run tool/contact_index_check.dart
flutter test --reporter expanded
flutter build ios --release --no-codesign
flutter build ios --simulator --debug
bash tool/check_simulators.sh
flutter build apk --debug
```

尚需在實機驗證 Face ID、裝置鎖、網路切換、速度與真實信件驗證。若要發佈 TestFlight 或商店版，需要另行完成簽章、隱私揭露、帳號刪除流程與上架審查。簽章私鑰、密碼及客戶資料不得放進公開專案。
