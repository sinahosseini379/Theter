# Theter · Galaxy S8 + iPhone

نسخه‌ی سفارشی [Tether 1.3.8](https://github.com/amirwmr/tether/tree/v1.3.8) برای انتقال تماس، پیامک و مخاطبین گوشی سیم‌کارت‌دار سامسونگ به آیفون از طریق شبکه‌ی محلی. این پروژه مستقل از نسخه‌ی اصلی است.

## Phone | اندروید ۲۷ و آیفون ۲۳

[دانلود فایل‌های نهایی](https://github.com/sinahosseini379/Theter/releases/tag/s8-v27) · [گزارش آزمایش‌ها](s8/research/README.md) · [راهنمای ساخت](s8/README.md)

برای نصب روی سامسونگ از [Phone-v27.apk](https://github.com/sinahosseini379/Theter/releases/download/s8-v27/Phone-v27.apk) استفاده کنید. روی آیفون یکی از دو فایل نسخهٔ ۲۳ را با حفظ افزونهٔ ویجت امضا کنید. امضای متفاوت ممکن است به جفت‌سازی دوباره نیاز داشته باشد. مجوزهای پیش‌فرض تماس و پیام به پروفایل امضا وابسته‌اند. برای نمایش وضعیت روی صفحهٔ قفل بدون Dynamic Island، اعلان بی‌صدا را در Link انتخاب کنید.

| ماژول اختیاری KernelSU | کاربرد و محدودیت |
|---|---|
| [Phone S8 Receiver 1.0](s8/receiver-trial) | قطع خروجی گوشی بالایی هنگام انتقال تماس و بازیابی پس از پایان تماس روی SM-G950F با Android 16 و تراشهٔ صوتی Madera |
| [Phone S8 AQDG 2.0](s8/aqdg-persistent) | بارگذاری فریمور قدیمی بلوتوث در حافظه بعد از هر بوت، فقط برای Semco E32 با بیلد 1793040088. امضای مستقل سامسونگ تأیید نشده است. |

ماژول‌ها مستقل‌اند. برای بازگشت، ماژول مورد نظر را در KernelSU غیرفعال و گوشی را ری‌استارت کنید. پایداری ۲۴ ساعته در زمان انتشار هنوز تأیید نشده است.

## تاریخچهٔ نسخه‌های پیشین

### نسخهٔ ۱۸ آیفون با اندروید ۱۷

در صفحهٔ Link بخش «تماس با آیفون» را باز کنید. اگر «کنترل تماس با رابط سیستم» روشن باشد، برنامه تماس را با CallKit مدیریت می‌کند و صفحهٔ اختصاصی خودکار باز نمی‌شود. با لمس نوار سبز می‌توانید به کنترل‌های داخل برنامه برگردید. iOS نحوهٔ نمایش تماس را انتخاب می‌کند. رسیدن تماس ورودی به آیفون به دریافت رویداد از سامسونگ بستگی دارد.

برای نسخهٔ معمولی فایل Tether-S8-v18-unsigned.ipa را امضا کنید. اگر پروفایل امضا مجوز Default Calling App دارد، از Tether-S8-v18-calling-resign.ipa برای امضای مجدد استفاده کنید. در آیفون از iOS 18.2 به بعد به Settings → Apps → Default Apps → Calling بروید و در صورت نمایش Tether S8 آن را انتخاب کنید. اگر مجوز از امضای نهایی حذف شود، برنامه در این فهرست ظاهر نمی‌شود.

در نسخهٔ ۱۸ اعلان وضعیت معمولی به‌صورت پیش‌فرض برای نصب تازه انتخاب می‌شود. در Link برای استفاده از Live Activity گزینهٔ «اعلان وضعیت به‌جای Live Activity» را خاموش کنید. اعلان معمولی قابل حذف است.

## نسخهٔ آزمایشی ۱۷ برای هر دو گوشی

برای اتصال مجدد خودکار و کارت وضعیت روی صفحهٔ قفل، نسخهٔ ۱۷ را روی **هر دو گوشی** نصب کنید. فایل‌های بخش دانلود مربوط به نسخه‌های قبلی هستند. [راهنمای ساخت و آزمایش](s8/README.md)

۱. هنگام امضای IPA، افزونهٔ PhoneWidget را هم نگه دارید و امضا کنید. برای حفظ جفت‌سازی از همان شناسه و تیم امضای قبلی استفاده کنید.
۲. بلوتوث هر دو گوشی، سرویس اندروید و مجوزهای Bluetooth و Local Network آیفون را فعال کنید. در آیفون اجازهٔ Live Activities بدهید. اگر دستگاه‌ها هنوز جفت نیستند، یک بار QR را اسکن کنید.
۳. هنگام تغییر شبکه، هر دو گوشی را به یک وای‌فای مطمئن وصل کنید و گزینهٔ وای‌فای مشترک را روشن نگه دارید، یا آیفون را به هات‌اسپات سامسونگ وصل کنید. برنامه با کلیدهای قبلی آدرس جدید را جست‌وجو می‌کند. اتصال به خود شبکه را سیستم‌عامل انجام می‌دهد.
۴. در صفحهٔ Link آیفون می‌توانید نمایش وضعیت روی صفحهٔ قفل را خاموش کنید. کارت، وضعیت اتصال، شارژ سامسونگ، آنتن هر دو سیم‌کارت و زمان آخرین بررسی را نشان می‌دهد. بعد از پنج دقیقه بدون به‌روزرسانی، وضعیت نیاز به بررسی دارد.

در صفحهٔ Link، وضعیت «بلوتوث پس‌زمینه» و Background App Refresh جداگانه نمایش داده می‌شود. «در صف اجرای iOS» فقط به معنی ثبت درخواست است. زمان اجرا را iOS انتخاب می‌کند. در Settings → General → Background App Refresh وضعیت را بررسی کنید. حالت کم‌مصرف می‌تواند اجرای پس‌زمینه را متوقف کند.

اگر افزونهٔ PhoneWidget هنگام نصب حذف شده باشد، برنامه از اعلان عادی استفاده می‌کند. در Link می‌توانید «اعلان وضعیت به‌جای Live Activity» را هم دستی روشن کنید. در این حالت نمایش اعلان روی صفحهٔ قفل را در تنظیمات آیفون مجاز کنید. اعلان با تغییر وضعیت جایگزین می‌شود و قابل حذف است.

برای انتقال رویدادهای پس‌زمینه، گوشی‌ها باید در برد بلوتوث باشند. برنامه را از فهرست برنامه‌ها نبندید. iOS می‌تواند برنامه را معلق کند. [Live Activity](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) حداکثر هشت ساعت فعال می‌ماند. برای شروع دوباره، برنامه را باز کنید.

## اتصال از طریق وای‌فای مشترک

برای این قابلیت از اندروید v15 و آیفون v13 استفاده کنید. برای اتصال مجدد خودکار، نسخهٔ ۱۷ هر دو برنامه لازم است.

هر دو گوشی را به یک شبکهٔ مطمئن وصل کنید. در صفحهٔ جفت‌سازی سامسونگ «وای‌فای مشترک» را روشن کنید. چند ثانیه صبر کنید تا آدرس خصوصی سامسونگ کنار TCP ظاهر شود. سپس مرحلهٔ ۳ راه‌اندازی را انجام دهید. به هات‌اسپات نیازی نیست. این تنظیم با تغییر شبکه روشن می‌ماند. قبل از ورود به وای‌فای عمومی خاموشش کنید.

هر دو گوشی باید در یک زیرشبکهٔ IPv4 باشند. اگر مودم ارتباط بین دستگاه‌ها را مسدود کند (Client Isolation)، اتصال برقرار نمی‌شود. در نسخه‌های قبلی اگر آدرس سامسونگ تغییر کرد، کد جدید را اسکن کنید.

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
4. برای آزمایش اولیه روی آیفون برنامه را باز نگه دارید. در لاگ دنبال `session up` روی TCP و سپس `authenticated UDP ready` بگردید. در نسخه‌های قبلی بعد از تغییر آدرس شبکه دوباره QR بگیرید.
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
| v16 | Encrypted address discovery, BLE event wake and iPhone Live Activity |
| v17 | Background refresh, notification fallback, saved routes and authenticated hotspot discovery |

[Build and tests](s8/README.md) · [Historical notes](s8/history) · [Upstream documentation](UPSTREAM.md) · [MIT license](LICENSE) · [Notices](NOTICE)

The version tags reconstruct the source milestones from saved patches and projects. Historical instructions describe earlier builds. The upstream version file remains at 1.3.8.
