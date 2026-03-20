# HRVApp — iOS カメラ PPG・HRV 計測アプリ

スマートフォンのカメラ（PPG）を使ってリアルタイムに心拍変動（HRV）を計測するiOSアプリです。

---

## 動作環境
- iOS 16.0 以上
- iPhone（リアカメラ + LEDフラッシュ搭載機種）
- Xcode 15.0 以上

---

## セットアップ手順

### 1. Xcodeプロジェクトを新規作成
1. Xcode を開き **File → New → Project**
2. **App** を選択
3. 以下を設定：
   - Product Name: `HRVApp`
   - Interface: `SwiftUI`
   - Language: `Swift`
   - Use Core Data: OFF

### 2. ファイルをコピー
以下のファイルをプロジェクトにドラッグ＆ドロップ：

```
App/HRVApp.swift
Camera/PPGCameraManager.swift
Processing/PPGProcessor.swift
Processing/HRVCalculator.swift
Views/MeasurementView.swift
Views/ResultView.swift
```

デフォルトで生成される `ContentView.swift` は削除してください。  
（`HRVApp.swift` 内に `ContentView` を含めています）

### 3. Info.plist にカメラ許可を追加
Xcode の **Info タブ** から以下のキーを追加：

| Key | Value |
|-----|-------|
| Privacy - Camera Usage Description | 心拍変動（HRV）を測定するために、カメラとフラッシュを使用します。指先をカメラに当てて測定します。 |

または `Info.plist` ファイルを直接プロジェクトのルートに配置。

### 4. Signing の設定
**TARGETS → Signing & Capabilities** で  
Team を自分の Apple ID に設定してください。

### 5. 実機でビルド
シミュレーターではカメラが使えないため、**実機（iPhone）に接続**してビルドしてください。

---

## 使い方
1. アプリを起動して「計測開始」をタップ
2. **リアカメラのレンズとフラッシュを指先で完全に覆う**
3. 60秒間静止して待つ
4. 計測完了後、HRV結果画面が表示される

---

## 出力される指標

### 時間領域
| 指標 | 説明 |
|------|------|
| AVNN | 平均NN間隔（ms） |
| SDNN | NN間隔の標準偏差 — 自律神経全体の活動量 |
| rMSSD ★ | 隣接差の二乗平均平方根 — 副交感神経の主指標 |
| NN50 | 隣接差 > 50ms の拍数 |
| pNN50 | NN50の割合（%） |

### 周波数領域
| 指標 | 説明 |
|------|------|
| TOTPWR | 全帯域パワー（ms²） |
| LF | 低周波成分 0.04–0.15 Hz |
| HF | 高周波成分 0.15–0.40 Hz（副交感神経） |
| LF/HF | 交感/副交感バランス比 |
| LF nu / HF nu | 正規化単位（%） |

---

## 参考基準値（安静時・一般成人）

| 年代 | rMSSD | SDNN | TOTPWR |
|------|-------|------|--------|
| 20代 | 35–65 ms | 35–60 ms | 1000–3500 ms² |
| 30代 | 30–55 ms | 30–55 ms | 800–2800 ms² |
| 40代 | 25–48 ms | 25–50 ms | 600–2200 ms² |
| 50代 | 20–42 ms | 20–45 ms | 400–1800 ms² |
| アスリート | 50–100 ms以上 | 60–150 ms以上 | 2000–10000 ms²以上 |

---

## 注意事項
- 食後・カフェイン摂取後・運動直後は測定を避けてください
- 共鳴呼吸（約6回/分）中はLF/HFが20〜60以上になるのが正常反応です
- 医療機器ではありません。健康管理の参考としてご使用ください
