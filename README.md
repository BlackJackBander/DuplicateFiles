# Find-MovieDuplicates.ps1

Поиск дубликатов фильмов на локальных и сетевых дисках через двухэтапное хеширование чанков.

## Как это работает

Скрипт находит точные копии файлов через многоступенчатую фильтрацию:

1. **Сбор файлов** — сканирование заданных дисков по расширению и размеру
2. **Группировка по размеру** — файлы с уникальным размером исключаются мгновенно
3. **Chunk-префильтр** — сравнение хешей первых и последних 40 МБ (быстрый отсев)
4. **Полное хеширование** — только для оставшихся кандидатов (MD5 или SHA1, буфер 10 МБ)

Такой подход экономит I/O и время — большинство «псевдо-дубликатов» отбрасывается без обращения ко всему файлу.

## Быстрый старт

```powershell
# Только просмотр (без удаления)
.\Find-MovieDuplicates.ps1 -DryRun

# Стандартный запуск с интерактивным выбором
.\Find-MovieDuplicates.ps1

# Более строгая проверка через SHA1
.\Find-MovieDuplicates.ps1 -HashAlgorithm SHA1

# Минимальный размер 500 МБ
.\Find-MovieDuplicates.ps1 -MinFileSize 500MB
```

## Настройка

Укажите пути к вашим хранилищам в `$MovieDrives`:

```powershell
$MovieDrives = [ordered]@{
    "NAS"     = "\\192.168.1.10\Movies"
    "External" = "H:\"
    "Backup"  = "\\Server\Media"
}
```

## Параметры

| Параметр | Значение по умолчанию | Описание |
|----------|----------------------|----------|
| `-HashAlgorithm` | `MD5` | Алгоритм: `MD5` или `SHA1` |
| `-MinFileSize` | `100MB` | Пропускать файлы меньшего размера |
| `-DryRun` | `off` | Только просмотр, без удаления |

## Интерфейс удаления

После анализа скрипт показывает группы дубликатов с пометками:

- **[KEEP]** — первый файл в группе (сохраняется)
- **[DEL]** — потенциальные дубликаты

Возможные действия:

| Клавиша | Действие |
|---------|----------|
| `Y` | Удалить все отмеченные дубликаты |
| `N` | Отмена |
| `A` | Удалить всё автоматически |
| `1,2,3` | Удалить файлы по индексам |

# Find-MovieDuplicates.ps1

ローカルおよびネットワークドライブ間で、2段階チャンクハッシュ法を用いて映画ファイルの重複を探すPowerScriptスクリプトです。

## 動作原理

このスクリプトは多段階フィルタリングを通じて正確なファイルコピーを検出します：

1. **ファイル収集** — 指定されたドライブを拡張子とサイズでスキャン
2. **サイズでグループ化** — 一意のサイズのファイルは即座に除外
3. **チャンク事前フィルタ** — 先頭と末尾の40 MBのハッシュを比較（高速絞り込み）
4. **完全ハッシュ化** — 残った候補のみに対して実行（MD5またはSHA1、バッファ10 MB）

このアプローチにより、I/Oと時間を節約します — 「疑似重複」の大部分はファイル全体を読まずに除外されます。

## クイックスタート

```powershell
# プレビューのみ（削除なし）
.\Find-MovieDuplicates.ps1 -DryRun

# 対話型選択付きで通常実行
.\Find-MovieDuplicates.ps1

# SHA1による厳格な検証
.\Find-MovieDuplicates.ps1 -HashAlgorithm SHA1

# ファイルの最小サイズを500 MBに設定
.\Find-MovieDuplicates.ps1 -MinFileSize 500MB
```

## 設定

`$MovieDrives` にストレージのパスを指定します：

```powershell
$MovieDrives = [ordered]@{
    "NAS"      = "\\192.168.1.10\Movies"
    "External" = "H:\"
    "Backup"   = "\\Server\Media"
}
```

## パラメータ

| パラメータ | デフォルト | 説明 |
|-----------|-----------|------|
| `-HashAlgorithm` | `MD5` | アルゴリズム：`MD5` または `SHA1` |
| `-MinFileSize` | `100MB` | これより小さいファイルをスキップ |
| `-DryRun` | `off` | プレビューのみ、削除しない |

## 削除インターフェース

分析後、スクリプトは重複グループをタグ付きで表示します：

- **[KEEP]** — グループの最初のファイル（保持）
- **[DEL]** — 潜在的な重複ファイル

利用可能な操作：

| キー | 操作 |
|-----|------|
| `Y` | _markedされた重複をすべて削除 |
| `N` | キャンセル |
| `A` | すべてを自動的に削除 |
| `1,2,3` | インデックスでファイルを指定して削除 |

## 依存関係

- Windows PowerShell 5.1 または PowerShell 7+
- .NET Framework（Windowsに同梱）
- 外部モジュール不要

## 国際化バージョン

| 言語 | ファイル |
|------|---------|
| 🇷🇺 ロシア語 | [README.md](README.md) |
| 🇬🇧 英語 | [README.en.md](README.en.md) |
| 🇯🇵 日本語 | [README.ja.md](README.ja.md) |

# Find-MovieDuplicates.ps1

Find duplicate movie files across local and network drives using two-stage chunk hashing.

## How It Works

The script finds exact file copies through multi-stage filtering:

1. **File Collection** — scan specified drives by extension and size
2. **Size Grouping** — files with unique sizes are excluded instantly
3. **Chunk Pre-filter** — compare hashes of first and last 40 MB (fast eviction)
4. **Full Hashing** — only for remaining candidates (MD5 or SHA1, 10 MB buffer)

This approach saves I/O and time — most "pseudo-duplicates" are discarded without reading the entire file.

## Quick Start

```powershell
# Preview only (no deletion)
.\Find-MovieDuplicates.ps1 -DryRun

# Standard run with interactive selection
.\Find-MovieDuplicates.ps1

# Stricter verification via SHA1
.\Find-MovieDuplicates.ps1 -HashAlgorithm SHA1

# Minimum file size 500 MB
.\Find-MovieDuplicates.ps1 -MinFileSize 500MB
```

## Configuration

Specify paths to your storage in `$MovieDrives`:

```powershell
$MovieDrives = [ordered]@{
    "NAS"      = "\\192.168.1.10\Movies"
    "External" = "H:\"
    "Backup"   = "\\Server\Media"
}
```

## Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `-HashAlgorithm` | `MD5` | Algorithm: `MD5` or `SHA1` |
| `-MinFileSize` | `100MB` | Skip files smaller than this |
| `-DryRun` | `off` | Preview only, no deletion |

## Deletion Interface

After analysis, the script shows duplicate groups with tags:

- **[KEEP]** — first file in group (kept)
- **[DEL]** — potential duplicates

Available actions:

| Key | Action |
|-----|--------|
| `Y` | Delete all marked duplicates |
| `N` | Cancel |
| `A` | Delete everything automatically |
| `1,2,3` | Delete files by index |

## Dependencies

- Windows PowerShell 5.1 or PowerShell 7+
- .NET Framework (included with Windows)
- No external modules required

## International Versions

| Language | File |
|----------|------|
| 🇷🇺 Russian | [README.md](README.md) |
| 🇬🇧 English | [README.en.md](README.en.md) |
| 🇯🇵 Japanese | [README.ja.md](README.ja.md) |


## Зависимости

- Windows PowerShell 5.1 или PowerShell 7+
- .NET Framework (входит в поставку Windows)
- Никаких внешних модулей
