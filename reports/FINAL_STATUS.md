# گزارش نهایی RTL Muqarnas-NoC

## وضعیت کلی: **BLOCKED** (اجرای RTL ممکن نشد)

- تاریخ/محیط: 2026-10-23، Ubuntu 24.04.4 amd64، ۱ CPU، بدون sudo، **بدون DNS/اینترنت**.
- دلیل: هیچ‌کدام از Icarus Verilog، Verilator، GTKWave، Yosys نصب نیستند؛ `apt-get update` با «Could not resolve» شکست خورد؛ `pip` هم بسته‌ای پیدا نکرد؛ هیچ بسته آفلاین روی دیسک نبود. شواهد: `logs/environment.txt`، `logs/original_run_attempt.log` (کد خروج 127)، `logs/stage_status.csv`.

## ابزارها
| ابزار | نسخه | وضعیت |
|---|---|---|
| Icarus Verilog | — | نصب نیست |
| Verilator | — | نصب نیست |
| GTKWave | — | نصب نیست |
| Yosys | — | نصب نیست |
| Python / GCC / Make | 3.12.3 / 13.3.0 / 4.3 | موجود |

## وضعیت هر آزمون (صادقانه)
| آزمون | وضعیت | شواهد |
|---|---|---|
| تست‌بنچ اصلی route unit | **NOT RUN** (exit 127) | logs/original_run_attempt.log |
| تست exhaustive route unit (TB جدید) | NOT RUN | tb/tb_route_exhaustive.sv |
| unit FIFO / arbiter | NOT RUN | tb/tb_unit_*.sv |
| TB کامل NoC (۱۷ تست، assertions، sweep) | NOT RUN (کامپایل‌نشده) | tb/tb_muqarnas_noc16.sv |
| Lint / سنتز Yosys | NOT RUN | — |
| Waveform | تولید نشد | — |

**هیچ PASS مربوط به RTL ادعا نمی‌شود.** کد جدید هرگز توسط کامپایلر دیده نشده؛ احتمال خطای نحوی/اتصال وجود دارد و باید از لاگ واقعی رفع شود.

## آنچه واقعاً اجرا شد (مدل پایتونی، نه RTL)
- `scripts/model_route_audit.py` (پورت خط‌به‌خط route unit): ۱۶-PE ۱۶٬۳۸۴ مسیر همگی تحویل؛ ۲۵۶-PE (نمونه‌گیری‌شده) ۱۳۶٬۴۴۸ مسیر تحویل ولی **۲۰۴ یال قطری غیرقانونی** در نسخه اصلی → FIX-1؛ پس از اصلاح ۰.
- `scripts/model_noc_cycle.py` (مدل چرخه‌ای ریزمعماری جدید): تأخیر تک‌بسته inter-domain=۴، مجاور درختی=۲، مجاور express=۱، قطری=۲/۱ چرخه؛ ۴۸ اجرای تصادفی بدون گم‌شدن/deadlock. توان عملیاتی uniform در بار ۰٫۴ حدود ۰٫۲۲ flit/cycle/PE (زیر کران ایده‌آل ۰٫۳۱۲۵ مقاله؛ به‌دلیل HoL و بافر محدود).
- این اعداد **MODEL** هستند و فقط انتظارات طلایی برای مقایسه با RTL‌اند (`results/model/`).

## BookSim2
فایل نتایج BookSim2 در دو ZIP ورودی **وجود نداشت**؛ بررسی نشد.

## محدودیت‌ها
- فقط ۱۶ PE؛ شبکه ۲۵۶ ساخته نشد. بسته تک‌flit؛ VC/چندflit ندارد.
- RTL کامپایل‌نشده؛ SVA واقعی استفاده نشد (چکرهای رویه‌ای معادل نوشته شد). formal انجام نشده.
- PPA/فرکانس/توان: اندازه‌گیری نشده.

## اجرای مجدد (روی ماشین دارای iverilog ≥ 11)
```bash
cd Muqarnas-NoC-RTL-Final
make all          # یا: make quick
cat logs/stage_status.csv
```
سپس لاگ‌های `logs/*_compile.log` و `logs/*_sim.log` را برای رفع خطا بفرستید. نتایج `results/raw/metrics_sweep.csv` فقط پس از اجرای واقعی تولید می‌شود؛ `make plots` فقط از آن نمودار می‌سازد.
