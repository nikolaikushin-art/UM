# iOS — App Store release

Requirements: a Mac with **Xcode 26** or newer (the project uses Swift 6.2 main-actor defaults), an Apple Developer account (99 USD/year)
in the name of the studio's company.

## 1. Open and sign

1. Open `ios-unique-detailing-ops/UniqueDetailingOps.xcodeproj`.
2. Target **UniqueDetailingOps** → *Signing & Capabilities* → choose your **Team**.
   Bundle ID is `lt.uniquemotorworks.ops` (change it here if the studio wants another).
3. Do the same for the two test targets (`…ops.tests`, `…ops.uitests`).
4. Product → Test (⌘U) once: the test suite covers money in euro cents, Lithuanian
   phone numbers, the three languages, roles, payments and refunds.

## 2. Version

*General* tab: Version `1.0.0`, Build `1`. Increase Build for every upload.

## 3. Archive and upload

1. Choose *Any iOS Device (arm64)* as destination.
2. Product → Archive → *Distribute App* → *App Store Connect* → Upload.

## 4. App Store Connect

- **New app**: platform iOS, name *Unique Motorworks*, primary language *Lithuanian*,
  bundle ID `lt.uniquemotorworks.ops`, SKU `uniquemotorworks-ops`.
- **Category**: Business. **Age rating**: 4+.
- **Localizations**: add Lithuanian, English (U.K.) and Russian; texts are in
  `STORE_LISTING.md`.
- **Privacy policy URL**: `https://umw-web.vercel.app/privacy.html` (built from
  `docs/PRIVACY_POLICY.md` + `tools/company.json` by `python3 tools/build_privacy.py`;
  fill the company name and code first — Apple rejects placeholders).
- **Support URL**: `https://uniquemotorworks.lt` (Kontaktai page). Remove the spam
  links on the Kontaktai and Konsultacija pages first — reviewers open this URL.
- **App Privacy** (nutrition label) — answer exactly like `PrivacyInfo.xcprivacy`:
  *Data Used to Track You*: none. *Data Linked to You* → **Contact Info**: Name, Email
  Address, Phone Number; **User Content**: Photos or Videos, Other User Content;
  **Identifiers**: User ID — each with purpose **App Functionality** only, *not used for
  tracking*. (This covers the optional studio sync; without sync nothing leaves the
  device, but the label must describe what the app can do.)
- **Encryption**: already declared (`ITSAppUsesNonExemptEncryption = NO`).
- **Distribution — must be Unlisted (or Custom app), not public.** A staff-only app
  with public distribution is rejected under Guideline 3.2 ("intended to be used by a
  specific business"). Submit the build for review with the note below, then request
  unlisted distribution at developer.apple.com/support/unlisted-app-distribution. The
  app is then installed only through its direct link and never appears in search.

## 5. Review notes (paste into *App Review Information*)

Sign-in required: **Yes** → User name `review@uniquemotorworks.lt`, Password: the review
password. Paste into *Notes*:

> This app is intended for unlisted distribution: it is the internal operations tool of
> the Unique Motorworks car-aesthetics studio in Klaipėda, Lithuania, used only by its
> staff. There is no public registration; staff logins are issued by the studio
> manager. To review: on the sign-in screen tap "Susieti įrenginį" (Link this device),
> paste the pairing code below and tap "Prisijungti prie studijos", then sign in with
> the review login. Pairing code: `UMW1.…`. The interface language can be switched to
> English at the bottom of the sign-in screen (EN). Camera and photo library document
> the car's condition at check-in; Face ID is optional (Studija → Saugumo centras →
> App lock). The account can be deleted in Studija → Saugumo centras → Ištrinti paskyrą.

Create the review login before submitting: the manager adds it in the app, Studija →
Komanda (role *Vadovas*), then signs in once with it to set the password. Use a separate
studio for review if the studio already holds real client data.

## 6. Screenshots

Required sizes: 6.9" iPhone (1320×2868) and 13" iPad (2064×2752). Use a Debug build
in the simulator (it contains demo data in Lithuanian) and take screenshots of:
Today, an order card, check-in with signature, invoice, price list.
