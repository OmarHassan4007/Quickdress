# NFR-02 Proxyman check: what leaves the phone

**Requirement.** Wardrobe photos, item data and calendar information stay on the phone. No personal data leaves it without explicit consent.
**When.** Run it once now as a baseline, and again in Sprint 3 once the weather source and the Gemini plug-in are connected (Design Specification, Table 6).
**Pass mark.** With AI suggestions off, the only requests are to the weather service, carrying a rounded location. With AI suggestions on, the Gemini request contains none of the fields listed as never sent: photos, item names, calendar event titles, or the user's location.
**Owner.** Part E (Marwan).

## Setup (Simulator, about 10 minutes)

1. Install Proxyman for Mac from proxyman.com and open it.
2. In Proxyman, choose **Certificate > Install Certificate on iOS > Simulators** and follow the steps. This lets Proxyman read HTTPS traffic from the Simulator.
3. Boot the iPhone Simulator, then build and run Quickdress from Xcode on it.
4. In Proxyman, clear the list (Cmd+K) and type `quickdress` or leave the filter empty to see everything from the Simulator.

To check on a real iPhone instead, follow Proxyman's **Certificate > Install Certificate on iOS > Physical Devices** guide. It needs the phone and the Mac on the same Wi-Fi.

## Steps

Run every step twice: first with **Settings > AI suggestions** off (the default), then with it on.

1. Add an item with the camera and one from the photo library.
2. Open Today and wait for the outfit. Allow Location and Calendar when asked.
3. Swap a piece, tap New outfit, then Wear this.
4. Change today's filters and apply them.
5. Open Settings and change the no-repeat period.
6. Open the Wardrobe tab, filter it, open an item, edit it, delete it.

After each run, export the session from Proxyman (**File > Export > HAR**) and save it next to this file as `NFR-02 consent off.har` and `NFR-02 consent on.har`.

## What to look for

- **Hosts.** List every host in the session. With consent off, expect only `api.open-meteo.com` (or Apple's WeatherKit hosts if WeatherKitSource is on). Apple system traffic from the Simulator itself can be ignored.
- **Weather request.** Open it and check the query: `latitude` and `longitude` should have two decimals only (about 1 km), and nothing else about the user.
- **Gemini request** (Sprint 3, consent on only). Open the request body and confirm it has item IDs and attributes only: no image data, no item names, no event titles, no coordinates.
- **Anything else** is a fail. Write down the host and what it carried.

## Baseline (state of `main` on 1 Dec 2026)

Today now gets the weather from Open-Meteo, and the Gemini plug-in isn't built. So the expected result, with consent on or off, is **one kind of request from Quickdress: `GET https://api.open-meteo.com/v1/forecast`** with `latitude` and `longitude` rounded to two decimals, the hourly fields, `timezone=auto` and today's date. It is sent when Today first loads each day, and again only if that try failed. The calendar is connected too, but EventKit reads events on the phone, so it should add no requests at all. Anything else from Quickdress is a fail.

## Results

| Run | Date | Consent | Hosts seen | Weather query OK? | Gemini body OK? | Pass? |
|---|---|---|---|---|---|---|
| Baseline | | off | | n/a | n/a | |
| Baseline | | on | | n/a | n/a | |
| Sprint 3 | | off | | | n/a | |
| Sprint 3 | | on | | | | |
