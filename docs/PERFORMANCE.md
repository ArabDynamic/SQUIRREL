# Editor measurements · قياسات المحرّر

**1.0.0 beta 1** · Apple M1 Pro · macOS 27.3 · Xcode 27.2 · arm64 release build with Rust, syntax coloring and autosave.

<p dir="rtl">هذه قياسات على جهاز واحد. اختبرنا إدراج حرف في نهاية ملف نصي اصطناعي داخل محرّر خارج الشاشة. زمن الإدراج ينتهي عند عودة الدالة ولا يشمل اكتمال الرسم على الشاشة. يختلف الأداء مع النص العربي وطول السطر ونوع التخزين وحالة الجهاز.</p>

| File · الحجم | Open, ms · الفتح | Median insertion, ms · وسيط الإدراج | Process footprint, MiB · الذاكرة |
| --- | ---: | ---: | ---: |
| 4 MiB | 17.41 / 22.19 / 20.96 | 0.73 / 0.85 / 0.82 | 58.06 / 55.97 / 56.69 |
| 16 MiB | 53.11 / 53.96 / 51.94 | 0.70 / 0.70 / 0.66 | 112.94 / 113.45 / 128.75 |

Each column shows three runs in order. [EditorBenchmark.swift](../Sources/SquirrelApp/Editor/EditorBenchmark.swift) writes temporary Swift files using repeated 64-byte ASCII lines. It opens them in an offscreen AppKit window, waits for the document and lays out the view. Each insertion number is the median of seven calls to `insertText` at the end of the file. The first insertion took up to 7.52 ms across the two sizes shown. The harness checks the saved bytes after each size.

Open times include document loading and layout work, with recently written files that can benefit from filesystem caching. Insert times exclude the rest of the display pipeline. Memory is a process sample after editing, not peak usage. A long unbroken line, an extensive search or a different script can change these results. The separate [bilingual round-trip test](../Tests/SquirrelTests/RegressionTests.swift) checks correctness at the beginning, middle and end of a 65,536-line file with Arabic, English, emoji and CRLF endings.

## Idle sampling · الخمول

In one separate run, process CPU over three seconds was **0.020%** with a visible empty window, **0.047%** with a 4 MiB file visible and **0.003%** with the window hidden. Process footprints were 21.67, 48.75 and 48.84 MiB respectively. The short samples cover process CPU only. They cannot establish battery life or GPU use.

<p dir="rtl">قِيس وقت المعالج للعملية خلال ثلاث ثوانٍ في كل حالة. بقي الملف في الذاكرة عند إخفاء النافذة. هذه عينات قصيرة لا تقيس استهلاك البطارية أو معالج الرسوميات.</p>

## Reproduce · إعادة القياس

```sh
./build.sh
app=SQUIRREL.app/Contents/MacOS/SQUIRREL
for run in 1 2 3; do
  "$app" --editor-benchmark --syntax --autosave
done
"$app" --editor-benchmark --syntax --autosave --idle
```

The idle check briefly shows a test window. Run `./squirrel --benchmark` separately for the scanner, tokenization, bounded search and text buffer. Those numbers describe different operations from editor input.
