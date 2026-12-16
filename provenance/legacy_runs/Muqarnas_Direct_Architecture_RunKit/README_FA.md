# بستهٔ اجرای مقایسهٔ معماری‌های DNN و NoC برای Muqarnas-NoC

این بسته آماده‌سازی یک اجرای قابل‌بازتولید را فراهم می‌کند؛ **خود بسته شامل نتایج ساختگی یا ادعای اجرای MAERI/FEATHER/ROZK/PAC-NoC نیست**. کد مرجع این معماری‌ها روی این محیط قابل دریافت نبود (DNS/شبکهٔ خروجی غیرفعال است) و BSC، gem5/Garnet، STONNE و FEATHER در workspace نصب نشده‌اند. اسکریپت‌ها روی Ubuntu دارای دسترسی GitHub طراحی شده‌اند.

## تفکیک درستِ مسئله

مقایسه دو مسیر دارد و نتایج این دو مسیر نباید در یک ستون «تأخیر» مخلوط شوند:

1. **NoC در سطح بسته:** Muqarnas در کنار Mesh/Torus/Flattened Butterfly/Clos و سپس مدل معتبر ReNoC، SMART/OpenSMART، EVC یا GARNET. معیارها: میانگین/صدک تأخیر بسته، توان عملیاتی پذیرفته‌شده، میانگین hop، و اشغال لینک.
2. **شتاب‌دهنده در سطح لایه:** MAERI، FEATHER/NEST/BIRRD و مدل‌های DNN دیگر روی لایهٔ کانولوشن مشترک. معیارها: چرخهٔ هر لایه، MAC utilization، دسترسی‌های حافظه و در صورت استفاده از مدل انرژی/مساحت یکسان، انرژی و مساحت. چرخه‌های شبیه‌ساز لایه را نباید مستقیماً با تأخیر بستهٔ BookSim2 مقایسه کرد.

## بارکاری مشترک

فایل `workloads/common_workloads.csv` دو لایهٔ کوچک ولی واقعی‌نما را تعریف می‌کند:

- `conv3x3_16ch_8x8`: ورودی 8×8، فیلتر 3×3، 16 کانال ورودی و خروجی، batch=1، stride=1، بدون padding، خروجی 6×6، تعداد MAC برابر 82,944. برای FEATHER در im2col به GEMM با M=36, K=144, N=16 تبدیل می‌شود.
- `conv1x1_16ch_8x8`: ورودی 8×8، فیلتر 1×1، 16 کانال ورودی/خروجی، batch=1، خروجی 8×8، تعداد MAC برابر 16,384. تبدیل im2col معادل GEMM با M=64, K=16, N=16 است.

هدف اولیه برابر کردن شکل لایه و شمار multiplier/MAC unit (16) است. این به‌تنهایی برابری precision، حافظه، بافر، یا هزینهٔ سیم را تضمین نمی‌کند؛ این پارامترها باید از هر شبیه‌ساز ثبت و پیش از ادعای مقایسهٔ نهایی تأیید شوند.

## اجرا در Ubuntu

1. فایل ZIP را در Ubuntu استخراج کنید.
2. در پوشهٔ استخراج‌شده، برای اجرای خودکار همهٔ مدل‌هایی که ابزارهای لازمشان حاضر است، فقط یک فرمان اجرا کنید:

```bash
bash run_all_available.sh
```

اسکریپت وضعیت هر بخش را در `results/run_status.csv` ثبت می‌کند و معماری‌هایی را که ابزارشان نصب نیست، صریحاً `NOT_RUN` نگه می‌دارد. برای بررسی اولیهٔ محیط نیز می‌توان `bash scripts/preflight.sh` را اجرا کرد.

3. در صورت نیاز، اجرای هر آزمون را جداگانه انجام دهید. برای FEATHER/MINISA (نیازمند Python 3.13، Git و اینترنت):

```bash
bash scripts/run_feather_smoke.sh
```

4. برای اجرای یک لایه در STONNE با مدل fabric قابل پیکربندی MAERI-like (نیازمند Git و C++ compiler):

```bash
bash scripts/run_stonne_maeri_smoke.sh
```

این مرحله **شبیه‌سازی اصلی RTL منتشرشدهٔ MAERI با BSV نیست**؛ از STONNE و گزینه‌های fabric شبیه MAERI برای یک آزمون چرخه‌ای لایه استفاده می‌کند. کد اصلی MAERI در `https://github.com/maeri-project/MAERI_bsv` و framework لایه‌ای آن در `https://github.com/maeri-project/MAERI_bsv_sim_framework` قرار دارد و برای اجرای faithful باید نسخهٔ BSC و configهای مناسب نصب شوند.

خروجی‌ها در `results/` ذخیره می‌شوند. فایل `results/result_schema.csv` الگوی ثبت نتایج است؛ مقدار خالی به معنی اندازه‌گیری‌نشده است، نه صفر.

## چرا بقیهٔ رقبا در این اسکریپت خودکار اجرا نمی‌شوند؟

- ReNoC نیازمند پیاده‌سازی دقیق سیاست پیکربندی و هزینهٔ reconfiguration است؛ یک graph با shortcut ثابت معادل مقالهٔ ReNoC نیست.
- SMART/OpenSMART نیازمند bypass چندپرشی و مدل زمان‌بندی/تأخیر سیم است؛ BookSim2 vanilla آن را خودکار بازتولید نمی‌کند و دسترسی به ابزار رسمی OpenSMART از صفحهٔ Synergy درخواست مخزن می‌خواهد.
- ROZK به zero-skipping محلی، dataflow tri-stationary و scheduler اختصاصی نیاز دارد.
- PAC-NoC به semantics واقعی aggregated multicast و پهنای‌باند tapering نیاز دارد.

برای این موارد، تا وقتی سورس اجرایی، RTL یا مدل معتبر به workspace اضافه نشود، ردیف نتایج مستقیم باید خالی بماند. اعداد مقاله‌های اصلی می‌توانند به‌عنوان **نتایج گزارش‌شده در مقاله** جداگانه نقل شوند، اما نباید به‌عنوان اجرای هم‌شرط پروژهٔ حاضر نمایش داده شوند.

## منابع مرجع

- FEATHER/MINISA: https://github.com/maeri-project/FEATHER
- MAERI BSV: https://github.com/maeri-project/MAERI_bsv
- MAERI simulation framework: https://github.com/maeri-project/MAERI_bsv_sim_framework
- STONNE: https://github.com/stonne-simulator/stonne
- OpenSMART: https://synergy.ece.gatech.edu/tools/opensmart/
- GARNET: https://synergy.ece.gatech.edu/tools/garnet/
- ROZK DOI: https://doi.org/10.1109/JSSC.2025.3604814
- PAC-NoC DOI: https://doi.org/10.1109/TVLSI.2026.3717165
- ReNoC DOI: https://doi.org/10.1145/2043662.2043669

## معیار پذیرش مقایسهٔ نهایی

تنها وقتی جدول نهایی مقاله به‌روزرسانی شود که (a) همهٔ اجراها موفق شده باشند، (b) شکل لایه و شمار MAC برابر ثبت شده باشد، (c) تعداد multiplierها و محدودیت حافظه/پهنای‌باند مستند باشد، (d) نسخهٔ ابزار، config و seed ذخیره شده باشد، و (e) معیارها از خروجی خام استخراج شده باشند. برای Muqarnas لازم است علاوه بر BookSim2، trace ترافیک متناظر با نگاشت لایه تولید شود؛ تا پیش از آن چرخهٔ کامل لایه برای Muqarnas موجود نیست.
