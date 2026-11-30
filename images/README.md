# Pictures

The cheetah is the program's mascot. As a broker, with waistcoat and teal
tie, he stands for the program. The earlier drawings show him as a courier
carrying a parcel. All artwork is original. Each picture the window shows
has a file for normal screens and one twice as large for dense screens.
`build-window.sh` puts them into the program, so nothing here is needed
beside the program file.

## The broker

| Files | What it shows | Where it is used |
| --- | --- | --- |
| `header.png`, `header-144.png`, `header-288.png` | The broker at his desk, on the phone, parcels beside him | The header of the window |
| `offer.png`, `offer-144.png`, `offer-288.png` | The broker holding a parcel out | The first start, beside "Add a catalog site...". The empty right side before a package is selected. Small beside the portfolio line on the Installed tab and at the top of the portfolio dialogs |
| `move.png`, `move-144.png`, `move-288.png` | The broker striding with briefcase and parcel | Beside the log while an install, an update or a rollback runs |
| `empty.png`, `empty-96.png`, `empty-192.png` | The broker shrugging beside an empty shelf | The list when nothing matches, and the Catalog tab when a site is set and nothing was read yet |
| `building.png`, `building-96.png`, `building-192.png` | The broker on the phone beside a parcel and a wrench | Beside the log while other work runs: reading the catalog, removing, cleaning up, checking the setup |
| `installed.png`, `installed-96.png`, `installed-192.png` | The broker with a thumb up beside an open parcel | The "Installed in ..." card on a package's About page |
| `sheet.png` | Every broker picture on a light and a dark background | Not in the program. For looking at the set |

## The application icon

| Files | What it shows | Where it is used |
| --- | --- | --- |
| `../icons/ppb.png` | The broker's portrait with a small parcel, 512 pixels | The icon of the window and the taskbar. `build-macos.sh` makes the bundle icon from it |
| `../icons/ppb.ico` | The same in 16, 24, 32, 48, 64 and 256 pixels | The icon Windows shows for the program file |
| `../icons/ppb-16.png` to `../icons/ppb-256.png` | The single sizes. The three smallest are a simpler drawing | Kept for packaging. The largest stands in when `ppb.png` is missing |

## The courier

| Files | What it shows | Where it is used |
| --- | --- | --- |
| `courier.png`, `courier-144.png`, `courier-288.png` | The courier carrying a wrapped parcel | The Installed tab while nothing is installed in the chosen installation |
| `courier-empty.png`, `courier-empty-96.png`, `courier-empty-192.png` | The courier shrugging beside an empty shelf | The "Tested with" tab of a package nobody has reported a build of |
| `courier-building.png`, `courier-building-96.png`, `courier-building-192.png` | The courier with a wrench and a closed parcel | The "Check setup" dialog when a line needs a look |
| `courier-installed.png`, `courier-installed-96.png`, `courier-installed-192.png` | The courier with a thumb up and an open parcel | The "Check setup" dialog when everything is in order |
| `courier-alt-1.png`, `courier-alt-2.png` | Two more poses: standing with one parcel, striding with two | Not in the program |
| `courier-sheet.png` | Every courier picture and the courier icon on both backgrounds | Not in the program |
| `../icons/courier.png`, `../icons/courier.ico`, `../icons/courier-16.png` to `../icons/courier-256.png` | The courier's head with a parcel | Not in the program. The icon before the broker |

## Names

A number at the end of a name is the height in pixels. The file without a
number is the drawing at full size. In the program each picture has a
name made from `PCW` and its file name in capitals, and the larger file
has a `2` at its end: `images/offer-144.png` is `PCWOFFER`,
`images/offer-288.png` is `PCWOFFER2`. `paspackagebroker.rc` is that list.

The notice that slides in after an install is text only: the component
that shows it takes no picture. That is why the courier stands on the
Installed tab.

## The clips

| Files | What it shows | Where it is used |
| --- | --- | --- |
| `demo-browse-linux.webp` | Adding the catalog, a search, a README and the build reports | README.md |
| `demo-install-linux.webp`, `demo-install-macos.webp` | Choosing a Lazarus, an install and a removal | README.md |

They were recorded in a home folder made for the purpose, with stand-in
Lazarus builds.
