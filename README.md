# ed-refactor

把 Garmin 舊版 Java Web 系統（Struts、JSP、ExtJS、Servlet）重構成 Spring Boot + MyBatis + React / TypeScript 的 skill。也支援純 API 專案。

以畫面、文件、實作三階段進行，只在三個階段完成時停下來確認。文件寫入 `docs/modernization` 的 00 至 08。

## 安裝

把這個 repo 放到 skill 目錄，目錄名稱必須是 `ed-refactor`：

```
%USERPROFILE%\.claude\skills\ed-refactor
```

使用 `/ed-refactor`，或在提到舊系統重構、現代化、遷移到 Spring Boot / React 時觸發。

## 內容

| 路徑 | 用途 |
|---|---|
| `SKILL.md` | 流程、規則、觸發條件 |
| `references/` | 畫面、文件、實作、慣例、檢查清單 |
| `scripts/verify-docs.ps1` | 文件完成前自動檢查 |
| `scripts/verify-impl.ps1` | 實作完成前自動檢查 |

腳本在 Windows PowerShell 5.1 與 pwsh 都能執行。