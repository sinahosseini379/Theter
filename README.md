# Theter · Galaxy S8 + iPhone

نسخه‌ی سفارشی [Tether 1.3.8](https://github.com/amirwmr/tether/tree/v1.3.8) برای انتقال تماس، پیامک و مخاطبین گوشی سیم‌کارت‌دار سامسونگ به آیفون از طریق شبکه‌ی محلی. این پروژه مستقل از نسخه‌ی اصلی است.

## اتصال از طریق وای‌فای مشترک

برای این قابلیت از اندروید v15 و آیفون v13 استفاده کنید. برای ساخت v15 به [راهنمای ساخت](s8/README.md) مراجعه کنید.

هر دو گوشی را به یک شبکهٔ مطمئن وصل کنید. در صفحهٔ جفت‌سازی سامسونگ «وای‌فای مشترک» را روشن کنید. چند ثانیه صبر کنید تا آدرس خصوصی سامسونگ کنار TCP ظاهر شود. سپس مرحلهٔ ۳ راه‌اندازی را انجام دهید. به هات‌اسپات نیازی نیست. این تنظیم با تغییر شبکه روشن می‌ماند. قبل از ورود به وای‌فای عمومی خاموشش کنید.

هر دو گوشی باید در یک زیرشبکهٔ IPv4 باشند. اگر مودم ارتباط بین دستگاه‌ها را مسدود کند (Client Isolation)، اتصال برقرار نمی‌شود. اگر آدرس سامسونگ تغییر کرد، کد جدید را اسکن کنید.

## دانلود

[انتشار آزمایشی اندروید v15](https://github.com/sinahosseini379/Theter/releases/tag/s8-v15) با نسخهٔ قبلی آیفون سازگار است.

| دستگاه | فایل | نصب |
|---|---|---|
| Galaxy S8 | [Android v15 APK](https://github.com/sinahosseini379/Theter/releases/download/s8-v15/Tether-S8-Classic-v15.apk) | نصب یا به‌روزرسانی Tether S8 Classic |
| iPhone | [iOS v13 IPA](https://github.com/sinahosseini379/Theter/releases/download/s8-v14/Tether-S8-v13-unsigned.ipa) | برای iOS 17 به بالا، قبل از نصب با حساب خودتان امضا کنید |

شماره‌ها مربوط به نسخه‌ی برنامه‌اند. برای نسخهٔ ۱۵ نیازی به نصب مجدد برنامهٔ آیفون نیست. مسیر صوتی ویژه‌ی سامسونگ برای مدل SM-G950F روی Android 16 و SDK 36 طراحی شده و به روت نیاز ندارد.

## راه‌اندازی

1. برنامه‌ی اندروید را باز کنید، مجوزهای لازم را بدهید و راه‌اندازی دستیار صدای تماس را از داخل برنامه انجام دهید. بعد از ارتقا دستیار را دوباره راه‌اندازی کنید.
2. اگر از وای‌فای مشترک استفاده نمی‌کنید، هات‌اسپات S8 را روشن کنید و آیفون را به همان شبکه وصل کنید. مصرف اینترنت همراه ممکن است هزینه داشته باشد.
3. در صفحه‌ی اتصال اندروید منتظر نمایش TCP و آدرس خصوصی بمانید. کد QR پیش‌فرض را در صفحه‌ی Link آیفون اسکن کنید و مجوز Local Network بدهید. کد را با دیگران به اشتراک نگذارید.
4. روی آیفون برنامه را باز نگه دارید. در لاگ دنبال `session up` روی TCP و سپس `authenticated UDP ready` بگردید. در صورت تغییر آدرس شبکه، دوباره QR بگیرید.
5. برای آزمایش میکروفون از تنظیمات اندروید «میکروفون آیفون (S8)» را روشن کنید. یک تماس غیرحساس برقرار کنید و گوشی‌ها را با فاصله قرار دهید.

**حریم خصوصی تماس** — احتمال فعال ماندن هر دو میکروفون وجود دارد. انتقال بوق آزمایشی تأیید شده، اما انتقال کامل صدای میکروفون آیفون هنوز تأیید نشده است. در صورت قطع صدا تماس را پایان دهید و گزینه را خاموش کنید. اگر علامت هدفون باقی ماند، سامسونگ را ری‌استارت کنید. برای تماس اضطراری یا دریافت قطعی تماس در پس‌زمینه به این نسخه تکیه نکنید.

## Engineering notes

The iPhone uses private IPv4 endpoints from the QR code. Android accepts TCP on port 41783 from the same subnet. When enabled, shared Wi-Fi addresses come before hotspot and PAN addresses in the QR. Share VPN remains restricted to tethered interfaces. Bluetooth PAN can provide an alternate IP route. The Android service retains legacy BLE support. Call control and sync use the upstream authenticated protocol over TCP. Opus voice uses encrypted UDP with session-specific keys and TCP fallback. iOS can suspend networking in the background.

| Source milestones | Changes |
|---|---|
| v1–v5 | Bluetooth compatibility, GATT pacing, indications and Opus tuning |
| v6–v8 | UDP audio alongside Bluetooth control, reconnect and handshake experiments |
| v9–v10 | Local TCP pairing and control, encrypted UDP voice, burst buffering |
| v11–v12 | Receiver mute trials followed by virtual wired headphones during bridged calls |
| v13 | Adaptive iPhone playout and delay recovery |
| v14 | Optional Samsung uplink experiment with automatic cleanup |
| v15 | Opt-in shared Wi-Fi pairing and calls |

[Build and tests](s8/README.md) · [Historical notes](s8/history) · [Upstream documentation](UPSTREAM.md) · [MIT license](LICENSE) · [Notices](NOTICE)

The version tags reconstruct the source milestones from saved patches and projects. Historical instructions describe earlier builds. The upstream version file remains at 1.3.8.
