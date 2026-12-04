# UI design

Home places PERSONAL FINANCE above the bold MoneyTrack wordmark and uses a golden notification bell. The balance card separates the total from the side-by-side monthly income and expense figures with a subtle divider. The four square quick actions use green, red, royal blue and gold with labels below. The next meal card uses gold accents and sits above the compact expense chart and recent transactions. At narrow widths or larger text sizes, the quick actions wrap into two columns and the monthly figures can stack. The bottom destinations are Home, Wallets, Add, Reports and More with a green center Add button.

The supplied PNG is stored unchanged at `assets/branding/app_icon.png`. Android packages proportional raster derivatives for density-specific legacy and round icons, an inset adaptive foreground, and the launch splash. The original full-resolution source is not bundled as an additional Flutter asset.

| Role | Light | Dark |
| --- | --- | --- |
| Background | `#FFFFFF` | `#000000` |
| Cards | `#F3F4F6` | `#121212` |
| Balance card | `#DDF8EB` | `#101C17` |
| Green base accent | `#059669` | `#10B981` |
| Blue base accent | `#2563EB` | `#2563EB` |
| Gold base accent | `#EAB308` | `#EAB308` |
| Error | `#DC2626` | `#E5484D` |
| Primary text | `#111827` | `#FFFFFF` |
| Secondary text | `#374151` | `#B0B0B0` |
| Border variant | `#D1D5DB` | `#262626` |

Material 3 generates accessible accent foregrounds from the base accents. Light blue and yellow tint surfaces are reserved for future features. The current app uses system fonts.
