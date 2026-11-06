# 實作完成前檢查清單

每項記錄通過或未通過。未通過要修正，修不了的寫進完成回報。純 API 跳過「前端」。

## 自動檢查

在新程式目錄外執行即可，`-Root` 指向新程式目錄：

```powershell
powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/verify-impl.ps1 -Root <新程式目錄> -ReferenceName <參考專案名稱>[,<其他名稱>] [-ApiOnly]
```

- [ ] 腳本全部 PASS。WARN（剩下的 `{{編號}}` 佔位符）全數列入完成回報的未實作。

腳本涵蓋：每個 mapping method 有 `@ServicesAuditLog`；沒有 `@Autowired`；Controller 不持有 Mapper；Mapper XML 的 `${}` 都有常數註解；Controller 與錯誤處理不把例外原文帶出；多資料來源時 `@Transactional` 指定 `transactionManager`；語系檔 key 一致；沒有寫死帳密或連線字串；沒有參考專案名稱；前端只在 `services` 使用 axios；頁面不再引用假資料。

## 人工檢查

### 流程

- [ ] 00 的必要參數都已確認，或在設定檔留 `{{編號}}` 佔位符並列入未實作。
- [ ] 05 每支 API 都有 Controller method，06 覆蓋率與 03 總表一致。
- [ ] 每個切片完成時都跑過測試；完成回報列出的命令是真的執行過的。

### 後端

- [ ] Controller 沒有 catch 業務例外，業務錯誤一律用 key 丟出。
- [ ] 主 Service 的編號註解與 05 的處理流程編號一致。
- [ ] 寫入 API 的測試涵蓋：驗證失敗不寫入、程序呼叫次數、失敗時已寫入資料是否保留。
- [ ] 後端測試通過。參考架構有 PMD 或 Checkstyle 時通過。

### 前端

- [ ] 每支 API 的 request、response 都有型別。
- [ ] 錯誤畫面列出後端 `details`；逾時不自動重送。
- [ ] 前端 lint 零警告、型別檢查、正式建置通過；有 formatter 時已執行。
- [ ] 瀏覽器走過每個保留頁面的主流程、空狀態、失敗狀態。

## 交付

- [ ] README 有本機啟動、設定鍵、API 列表、測試命令與結果、待確認參數、未驗證項目。
- [ ] `docs/modernization/README.md` 的階段狀態表已更新。
- [ ] 08 補上實作與文件的差異，以及實作中另外發現、未處理的問題。