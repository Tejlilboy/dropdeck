# Third-party notices

Dropdeck's own code is under the MIT license (see `LICENSE`). It builds on the projects below,
which keep their own licenses. The Windows installer ships these notices and the full license
texts in the app's `licenses` folder.

## Bundled in the Windows app (Dropdeck.exe / Dropdeck-Setup)

| Component | License | Source |
|---|---|---|
| Qt 6 and PySide6 / Shiboken6 (Qt for Python) | LGPL-3.0-only | https://code.qt.io, https://pypi.org/project/PySide6-Essentials/ |
| Python 3.12 runtime | PSF License | https://www.python.org |
| psutil | BSD-3-Clause | https://github.com/giampaolo/psutil |
| holidays | MIT | https://github.com/vacanza/holidays |
| python-dateutil | Apache-2.0 / BSD-3-Clause | https://github.com/dateutil/dateutil |
| tzdata | Apache-2.0 | https://github.com/python/tzdata |
| PyWinRT (winrt-runtime, Windows.Media.Control, Windows.Storage.Streams, Windows.Foundation) | MIT | https://github.com/pywinrt/pywinrt |
| pycaw | MIT | https://github.com/AndreMiras/pycaw |
| comtypes | MIT | https://github.com/enthought/comtypes |
| PyInstaller bootloader | GPL-2.0 with the bootloader exception (allows any license for the bundled app) | https://pyinstaller.org |

**Qt / PySide6 (LGPL-3.0):** Dropdeck uses the Qt and PySide6 libraries unmodified, as separate
DLL and `.pyd` files in the install folder (`_internal\PySide6`). You can replace them with your
own builds of compatible versions. The library source code is available from the links above;
the LGPL-3.0 and GPL-3.0 texts are in `licenses\`.

## Embedded in the source

- **Lucide icons** (SVG shapes in `windows/qml/Icon.qml`). ISC License.
  Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2022 as part of Feather (MIT).
  All other copyright (c) for Lucide are held by Lucide Contributors 2022.

  > Permission to use, copy, modify, and/or distribute this software for any purpose with or
  > without fee is hereby granted, provided that the above copyright notice and this permission
  > notice appear in all copies.
  >
  > THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS
  > SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL
  > THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY
  > DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF
  > CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE
  > OR PERFORMANCE OF THIS SOFTWARE.

- **Catppuccin Mocha palette** (colour values in `mocha.js` and the Catppuccin preset).
  MIT License, Copyright (c) 2021 Catppuccin. https://github.com/catppuccin/catppuccin

## Not covered by this repository's license

- `icons/garuda-grey.svg` is a recoloured Garuda Linux logo. The logo belongs to the Garuda Linux
  project; it's here for personal desktop theming only.
