# Readback

Find a file by the words you remember, even if they’re inside a screenshot. Drop screenshots or a folder of scanned documents into Readback. Apple Vision reads English and Korean on your Mac. Search a phrase, check the highlighted line against its source, then copy the line or export the matching pages as text.

**[Download Readback.dmg](https://github.com/gunnerkim97/Readback/releases/latest/download/Readback.dmg)** or check the [releases](https://github.com/gunnerkim97/Readback/releases/latest) page.

**macOS 14 or later** on Intel and Apple silicon. The app is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. You can also [build from source](#build-and-verify).

기억나는 문구로 스크린샷과 PDF를 찾아 원본에서 해당 줄을 확인하고 필요한 글자만 복사하세요. [한국어 빠른 시작](#한국어-빠른-시작)

![Readback showing search results alongside the highlighted text in a sample image](docs/preview.png)

## Install

Open `Readback.dmg`, drag **Readback.app** into **Applications**, then open it from there. Readback opens in the Dock with an empty session. It reads the files and folders you choose.

## Try it without your files

1. Choose **Try an example**. Readback generates four images and a two-page PDF in memory, then recognizes them with the same engine it uses for your files.
2. Search **Orbit**. The gallery pass has two matches. Use the arrows beneath the preview to jump between them. Click another line on the image to select it, or switch to **Text**.
3. Search **전시** and filter to **PDF**. Check the highlighted line against the source. **Copy line** puts the selected text on the system clipboard. **Copy page** includes every recognized line on the current page.
4. Choose **Add files** or drop a folder to replace the examples with your selection. **한국어** switches the controls to Korean.

## Find and keep what matters

- In Finder, use **Open With** or **Services → Find Text with Readback** on supported local files. You can also choose a folder in Readback. It includes supported files in visible subfolders. Choose only locations you want it to read.
- Results appear as each file finishes. **Stop** keeps completed files and discards work on the current file. An active Vision request may continue briefly. Click the warning count for categories of skipped inputs and other indexing notes.
- Search covers filenames and page text. Every word must appear somewhere on the page or in its filename. Enclose the whole query in double quotes to find a contiguous phrase in a single line or filename. For example, try `"전시 관람"`. Matching ignores case, accents and character width. An empty field lists all pages by name. Search accepts 32 distinct terms and up to 1,024 UTF-8 bytes.
- The best line, the number of matching lines and filename matches affect rank. Highlights surround whole recognized lines. **Text** lists the page in estimated reading order. Use the magnifier to enlarge the preview and the folder button to reveal an unchanged original in Finder.
- **Export text** asks for a new filename. The unencrypted UTF-8 file includes filenames and PDF page numbers. If any lines matched, the default saves just those lines and skips filename-only hits. Clear that option for complete matching pages. An empty search or filename-only search exports full pages in the current filter. Check the scope before saving.

## Permissions, privacy and limits

Choose only folders you want Readback to scan, including their visible subfolders. macOS may ask for access to protected folders. Readback can search existing screenshots without recording your screen.

Readback starts empty. It keeps previews, text and the index in memory. It has no background watcher, remote OCR, account, search history or automatic scan. **Clear** discards the session. Closing the window ends the app. Originals stay untouched. Copied text, exported files and any history maintained by macOS or other apps are separate.

A result is a snapshot. Add changed files again to refresh them. If recognition of a replacement fails, the earlier copy may remain. Revealing a file checks the original first. Images with tiny lettering, low contrast, unusual layouts or handwriting may yield missing or incorrect words. Verify important names, dates and numbers against the source.

| Scope | Limit |
| --- | --- |
| Sources | PNG, JPEG, TIFF, HEIC, HEIF, WebP, GIF, BMP and PDF. Only the first frame of a raster file is read. |
| Selection | Up to 300 inputs, 512 MiB in total, 32 MiB per file. Folder scanning stops after 25,000 entries or 12 nested levels. |
| Session | Up to 300 files, 400 pages and an estimated 96 MiB of retained index content. Temporary decoding and Vision require additional memory. |
| Images | At most 80 megapixels and 16,384 pixels per edge. Recognition uses up to 4,096 pixels on the long edge. |
| PDFs | Up to 20 pages per file, rasterized at 2,700 pixels on the long edge. Locked or copy-restricted documents are skipped. |
| Access | Hidden items, symbolic links, aliases, app packages, nonlocal volumes and undownloaded placeholders are skipped. |

### Shortcuts / 단축키

| Keys | English | 한국어 |
| --- | --- | --- |
| ⌘O | Add files or folders | 파일 또는 폴더 추가 |
| ⌘F | Focus search | 검색창으로 이동 |
| ⌘G / ⇧⌘G | Next / previous result | 다음 / 이전 결과 |
| ⌘] / ⌘[ | Next / previous matching line | 다음 / 이전 일치 줄 |
| ⌘Return / ⇧⌘Return | Copy line / page | 한 줄 / 페이지 복사 |
| ⇧⌘R | Show in Finder | Finder에서 보기 |
| ⌘E | Export text | 텍스트 내보내기 |
| ⇧⌘K | Clear the index after confirmation | 확인 후 색인 비우기 |
| ⌘W / ⌘Q | Close / quit | 창 닫기 / 종료 |

## 한국어 빠른 시작

macOS 14 이상에서 Intel Mac과 Apple Silicon Mac을 지원합니다. DMG를 열고 **Readback.app**을 **응용 프로그램** 폴더로 옮겨 실행하세요. 배포본은 임시 서명되었으며 Apple 공증을 받지 않아 처음 실행할 때 macOS가 차단할 수 있습니다.

<details>
<summary>한국어 화면 보기</summary>

![한글 검색 결과와 선택한 문서의 일치하는 줄을 함께 보여 주는 Readback 화면](docs/ko.png)

</details>

Mac에 내장된 Apple Vision으로 이미지와 PDF의 한글과 영어를 인식합니다. 처음 화면에서 **한국어**를 누르면 메뉴와 버튼이 한국어로 바뀝니다.

1. **예제 체험하기**를 누르면 앱이 이미지 4장과 두 페이지짜리 PDF를 만들고 직접 글자를 인식합니다. **Orbit**을 검색하고 미리보기 아래 화살표로 두 줄을 번갈아 확인해 보세요.
2. **전시**를 검색한 뒤 **PDF**를 선택하세요. 강조된 부분을 원본과 대조하고 **한 줄 복사**를 누르세요. 이미지의 다른 줄을 직접 누르거나 **텍스트** 탭에서 선택할 수도 있습니다.
3. **파일 추가**를 누르거나 폴더를 창에 놓으면 예제 대신 선택한 파일과 하위 폴더를 읽습니다. Finder의 **다음으로 열기** 또는 **서비스** 메뉴에서도 시작할 수 있습니다. **중지**를 누르면 완료된 파일만 남습니다. 진행 중인 인식 작업은 잠시 더 걸릴 수 있습니다.
4. 띄어 쓴 검색어는 파일 이름이나 같은 페이지 안에 모두 있어야 합니다. 검색어 전체를 `"전시 관람"`처럼 큰따옴표로 감싸면 한 줄 또는 파일 이름 안에서 연속된 구절을 찾습니다. 검색어를 비우면 이름순으로 표시합니다.
5. **텍스트 내보내기**로 새 UTF-8 파일을 저장합니다. 일치한 줄이 있으면 기본적으로 그 줄만 저장하고 파일 이름만 일치한 항목은 뺍니다. 옵션을 해제하거나 검색어가 비어 있거나 파일 이름만 일치하면 결과 페이지 전체를 저장합니다. 파일 이름과 PDF 페이지 번호도 포함되며 암호화되지 않습니다.

### 개인정보와 사용 한도

선택한 항목만 Mac에서 처리합니다. 자동으로 폴더를 감시하거나 서버에 전송하지 않습니다. **비우기**를 누르거나 창을 닫으면 메모리 색인이 사라집니다. 원본과 직접 내보낸 파일, 클립보드에 복사한 내용은 그대로 남습니다. 원본을 수정했다면 다시 추가하세요. 새 내용을 읽지 못하면 이전 결과가 남을 수 있습니다. 글자가 작거나 흐리면 인식이 틀릴 수 있으므로 중요한 정보는 원본과 대조하세요.

한 번에 최대 300개 항목과 총 512MiB, 파일당 32MiB까지 읽습니다. 세션당 최대 300개 파일과 400페이지, 색인 데이터는 추정치로 96MiB까지 보관합니다. 인식에 쓰이는 임시 메모리는 별도입니다. PDF는 20페이지까지 지원하며 잠금 또는 복사 제한이 있으면 건너뜁니다. 이미지는 최대 8천만 화소, 한 변 16,384픽셀까지 지원합니다. 숨김 항목, 링크, 별칭, 앱 패키지, 원격 볼륨과 다운로드되지 않은 파일은 제외합니다.

## Build and verify

Use a Mac with Python 3.9 or later and recent Xcode Command Line Tools including Swift. Sign in to a macOS desktop session and run the commands from the repository root.

```sh
python3 -B build.py
python3 -B build.py test
python3 -B build.py dmg
```

The first command creates `build/Readback.app`. The second runs the app’s checks. The third creates `build/Readback.dmg`.

To save test previews in a fresh directory, run the built executable directly.

```sh
work="$(mktemp -d)"
build/Readback.app/Contents/MacOS/Readback --self-test "$work"
```

The test uses real Vision on generated images and PDF pages, a temporary local folder, a simulated clipboard sink and an invisible offscreen view. It also checks stale replacements, hidden files, symlinks, size and traversal bounds, cancellation, export scope and a separate 400-page synthetic text search. The latter measures lookup only. Eight previews cover the regular window, compact and dark modes, Korean, zoom, text, folder results and the empty state. It does not exercise the live clipboard, Finder, the Services menu or save panels.

## License

Readback is available under the [MIT License](LICENSE).
