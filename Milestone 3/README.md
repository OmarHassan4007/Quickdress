# Milestone 3: Sprint 2

Sprint 2 built the daily outfit:
- one complete outfit every morning on Today, chosen for the real weather and the day's calendar (FR-05, FR-08, FR-11)
- swapping a piece, or asking for a new outfit (FR-06, FR-07)
- marking an outfit as worn, so it isn't repeated (FR-09)
- daily filters for transport, comfort and formality (FR-10)
- Settings with the AI consent text, and dark mode

## Files

| File | What it is |
|---|---|
| `Quickdress_Requirements_Specification.docx` / `.pdf` | Requirements Specification, revision 3, with a change log. Changes since revision 2 are shaded yellow, or start with **Changed in rev. 3**. |
| `Quickdress_Design_Specification.docx` / `.pdf` | Design Specification, revision 3, with a change log. The new section 8 is the lower-level design as built in Sprint 2: differences from the plan, the new types, a sequence diagram for showing today's outfit, a class diagram, the user interface and the tests. |
| `Presentation/Quickdress_Sprint2_Presentation.pptx` / `.pdf` | The 15-slide Sprint 2 deck. The .pptx has one image per slide and speaker notes. `Presentation/deck.html` is the source: open it in a browser to present. |
| `Demo/Quickdress_Sprint2_Demo.mp4` | A 1 minute 25 second demo of the app running in the iOS Simulator, with captions, played at 1.5 times normal speed. It shows real Open-Meteo weather for Cairo and a real calendar event. |

Revision 2 of both specifications stays in [`../Milestone 2`](../Milestone%202) for comparison. The test plans for the two checks still to run (NFR-04 usability, NFR-02 Proxyman) are in [`../Test plans`](../Test%20plans). Screenshots are in [`../Design/App screenshots`](../Design/App%20screenshots).

## Test totals

259 automated tests, 0 failures, on 1 December 2026:

| Suite | Tests |
|---|---|
| Core | 114 |
| Storage | 17 |
| Capture | 7 |
| Recommender | 31 |
| Context | 20 |
| App view models | 62 |
| End-to-end UI | 8 |
