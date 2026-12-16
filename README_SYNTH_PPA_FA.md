# آماده‌سازی سنتز و برآورد PPA برای Muqarnas-NoC

## مرحله فعلی: سنتز عمومی با Yosys

این بسته یک اجرای محدودشده از سنتز منطقی مستقل از فناوری فراهم می‌کند. تعداد سلول‌های منطقی عمومی و netlist تولید می‌شود. این خروجی را نباید «مساحت سیلیکون»، «فرکانس بیشینه» یا «توان مصرفی» معرفی کرد.

### نصب در Ubuntu

بسته ZIP را در پوشه `~/Downloads` قرار دهید و در ترمینال اجرا کنید:

```bash
cd ~/Downloads/Muqarnas-NoC-RTL-Final
unzip -o ~/Downloads/Muqarnas-NoC-Synthesis-Prep.zip -d .
chmod +x run_yosys_synth.sh
```

اگر Yosys نصب نیست:

```bash
sudo apt update
sudo apt install yosys
```

سپس:

```bash
./run_yosys_synth.sh
```

زمان پیش‌فرض 300 ثانیه است. برای تغییر محدودیت زمانی (مثلاً 600 ثانیه):

```bash
SYNTH_TIMEOUT=600 ./run_yosys_synth.sh
```

## خروجی‌ها

- `logs/yosys_generic_synth.log`: لاگ کامل زندهٔ Yosys
- `synthesis/yosys_stat.txt`: آمار سلول‌های عمومی
- `synthesis/muqarnas_noc16_generic.v`: netlist عمومی تولیدشده
- `reports/generic_synthesis_summary.txt`: خلاصه و محدودیت‌های گزارش

## چه چیزی برای PPA واقعی لازم است؟

1. انتخاب فناوری و کتابخانه سلول استاندارد، مثلاً SkyWater SKY130 HD برای یک baseline متن‌باز.
2. سنتز technology-mapped با Liberty `.lib` همان کتابخانه.
3. تعریف clock و تأخیرهای ورودی/خروجی در SDC؛ فایل `synthesis/muqarnas_baseline_10ns.sdc.template` فقط نقطه شروع فرضی 10 ns است و باید با هدف واقعی جایگزین شود.
4. برای زمان‌بندی قابل‌اتکاتر، اجرای floorplan/place/CTS/route و استخراج parasitics با جریان فیزیکی سازگار با PDK.
5. برای برآورد توان پویا، فایل فعالیت سوئیچینگ معتبر از شبیه‌سازی (`VCD` یا `SAIF`) به همراه Liberty و شرایط تحلیل لازم است. توان leakage نیز به کتابخانه و شرایط فرایندی/ولتاژ/دما وابسته است.

تا زمانی که مرحله مبتنی بر PDK و قیود زمان‌بندی اجرا نشده، هیچ عددی برای مساحت واقعی، فرکانس بیشینه یا توان وات گزارش نکنید. نتیجه شبیه‌سازی RTL با `TB_RESULT: PASS` صرفاً صحت تست‌های functional را برای آن پیکربندی تأیید می‌کند.
