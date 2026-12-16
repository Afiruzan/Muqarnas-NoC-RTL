# CHANGELOG

## کار انجام‌شده روی سورس اصلی
- `rtl/original/*` = نسخه اصلی بدون تغییر (SHA-256 با `MANIFEST.original.sha256` یکسان است؛ بررسی شد: همه OK).
- `rtl/routing/muqarnas_route_unit.sv` = نسخه کاری.

| ID | فایل | تغییر | دلیل | شواهد |
|---|---|---|---|---|
| FIX-1 | rtl/routing/muqarnas_route_unit.sv | افزودن شرط هم‌ترازی motif (`low_row%2==0 && low_col%2==0`) پیش از پذیرش لینک قطری | در حالت 256-PE قطر بین دو motif (مثل PE17→PE34) به‌عنوان لینک مستقیم پذیرفته و روی بیت motif 0 alias می‌شد | **فقط مدل پایتونی** (`logs/model_route_audit.log`): ۲۰۴ یال غیرقانونی در نسخه اصلی، ۰ در نسخه اصلاح‌شده. تأیید با شبیه‌ساز واقعی هنوز انجام نشده (`make all`: stage `route_exh_original` باید FAIL و `route_exh_fixed` باید PASS شود) |

## اجزای جدید (طراحی جدید، نه مشخصات موجود پروژه)
`rtl/common/{mq_defs.svh,mq_funcs.svh,mq_fifo.sv,mq_rr_arb.sv}`, `rtl/router/{mq_switch.sv,mq_tile.sv}`,
`rtl/endpoint/mq_pe_endpoint.sv`, `rtl/top/muqarnas_noc16.sv`, `tb/*`, `scripts/*`.
**هیچ‌کدام تاکنون کامپایل یا شبیه‌سازی نشده‌اند** (ابزار موجود نیست).
