# APEX Riviera 2.2.1

[Watch the 33.6-second gameplay reel with sound](Previews/2.2/OnTrack-web.mp4) · [Grid](Previews/2.2/FerrariGrid.png) · [Cockpit](Previews/2.2/Onboard.png) · [First chicane](Previews/2.2/Rettifilo.png) · [Lesmo](Previews/2.2/Lesmo.png) · [Rain](Previews/2.2/Downpour.png) · [Impact](Previews/2.2/Contact.png)

Open **APEX Riviera 2.2.1** in your Applications folder on an Apple silicon Mac running macOS 14 or later. The game runs natively in Swift, AppKit, Metal and AVAudioEngine. Local play works offline. The release archive contains **APEX Riviera.app**. If you already have an older copy, give the extracted app a distinct name before moving it.

On first launch, 2.2.1 copies your saved settings, career progress and records from 2.2. Without a 2.2 save it looks for 2.1 or 2.0 data and starts with Ferrari number 16 at Monza. Each app saves independently. Races in progress stay in the original app.

Choose **Driver List** to pick any of the [22 drivers](Previews/2.2/Drivers.png). Press **G** at the main menu or in Driver List for a [photograph of the selected car](Previews/2.2/Photography.png). Use **← / →** to browse and **Esc** to return. Browsing photos leaves the race selection alone.

Press **F** for full screen, **T** for frame rate, GPU time and internal resolution, and **M** for sound. For an unobstructed onboard view, choose **Solo Race**, cycle **C** to Cockpit and press **H** to hide the race overlays. The steering wheel still shows your speed, gear and energy. Press **H** again to restore the overlays.

## Start a race

Open **Race Setup** to change circuit, weather, time of day, distance, aerodynamics and starting tyres. The arrows beside the car number on the main menu also cycle through the entries. Try a clear midday run through the first chicane, then a [wet run](Previews/2.2/Wet.png) through Ascari. In the rain, compare the wet road in the mirrors with the drying line ahead.

| Circuit | Length | Character |
| --- | ---: | --- |
| Monza | 5.793 km | Long straights, Variante del Rettifilo, Lesmo, the Serraglio underpass and Ascari |
| Riviera | 2.98 km | Harbour straight, quick direction changes and climbing back section |
| Mont Azure | 3.34 km | Steeper hills, extra banked turns and a 32 m high point |
| Cap Soleil | 3.23 km | Fast waterfront sweep, switchbacks and a long return through town |

The model of [Monza](https://www.monzanet.it/en/circuit/) uses [Tomislav Bacinger’s geographic trace](https://github.com/bacinger/f1-circuits/blob/master/circuits/it-1922.geojson). The game smooths the centreline, reconstructs the first chicane and resamples the lap at 6,000 positions. Its lateral deviation from the source polyline measures 4.83 m RMS and 13.28 m at the largest departure. Those numbers compare two representations of the route. They do not measure accuracy against surveyed asphalt. The vertical profile, banking, gravel traps, trees, buildings, signs and trackside people are approximations. The other three layouts share a fictional coastal city.

The 2.2 reel uses the game's Metal renderer, simulation and audio mix. It follows an automated driver across separate runs, including a staged approach to an offset collision. Physics takes over from the initial positions and speeds. The reel was rendered offline at 2880 × 1008 and 60 FPS with the overlays hidden. For the interface, see the [main menu](Previews/2.2/Ferrari.png) and [instruments](Previews/2.2/Cockpit.png).

- **Solo Race** starts a 22-car race. **Split Screen** puts two local drivers in the same field.
- **Race Weekend** starts with a flying qualifying lap. The other 21 qualifying times come from the circuit's braking profile and weather-adjusted pace estimates. The qualifying result sets your starting position.
- **Time Trial** gives you a rolling start with the circuit to yourself. The game keeps lap records by course and weather. Your earlier Riviera record remains saved separately.
- **Championship** scores all four rounds, awarding 25, 18, 15, 12, 10, 8, 6, 4, 2 and 1 points. Finish each round and select Next Round. This mode lasts for the current session.
- **Driver Career** saves your team contract, completed rounds, credits, reputation, wins and titles on this Mac. Career keeps the three coastal rounds to preserve previous seasons. Meet team objectives to unlock other contracts.
- **Network Race** offers private two-driver rooms on a LAN or via direct IP. Both drivers need 2.2.1 because each Mac runs the same physics on shared inputs. Only the host starts a listener. The guest selects Join by IP and enters the host address and one-use room key. LAN keys use 16 digits and online keys use 24. Direct online play requires an already reachable IPv4 endpoint on TCP 47156. There is no public matchmaking service or relay. Time keeps advancing in the network pause menu.

## Driving

[Settings](Previews/2.2/Controls.png) → **Steering response** defaults to **Progressive**. The keyboard and D-pad turn in more gradually at speed. At 270 km/h a 100 ms tap requests 26.5% of full steering. Holding the key still reaches full lock. Releasing or reversing direction returns through centre quickly. The stick and wheel use a gentler response near centre. **Balanced** turns in faster. **Direct** restores immediate digital input.

The front and rear wing flaps adjust automatically on dry straights. Use **Boost** to deploy stored electrical energy. Braking replenishes the reserve. The game checks eligibility for **Overtake** at the start line using a gap of one second or less to the preceding car. This simplified model extends deployment at high speed and raises the energy recovery allowance.

| Action | Player 1 | Player 2 | Gamepad |
| --- | --- | --- | --- |
| Accelerate | W | ↑ | Right trigger |
| Brake | S | ↓ | Left trigger |
| Steer | A / D | ← / → | Left stick or D-pad |
| Boost | Left Shift | Right Shift | A or RB |
| Request or cancel pit stop | B | J | X |
| Change camera | C | C | Y |
| Pause or resume | P or Esc | P or Esc | Menu |

Solo drivers can use either set of driving keys. **R** restarts the entire local session with a fade, keeping your camera. When you release the steering at speed, the car settles onto its new line more gradually. The wall recovery assist activates only after contact and fades as you steer. You can take a wide line across a kerb without triggering it. A severe collision can cause a spin with assisted recovery. Select **Replay** on the results screen to watch the last 12 minutes. Press **C** for five views including Broadcast, **Space** to pause and **← / →** to seek five seconds. **Esc** returns to results.

Press **B** before entering the last 175 metres of a lap to request pit service. The crew works on the right at Monza and on the left at the three coastal circuits. The game manages the approach, speed limit, service and release. Tyre changes, damage and penalties affect the stop. Unserved penalties add to finish time. Inspect individual tyre temperatures, wear, pressure and brake heat on the pause screen. The virtual safety car limits speed for 9.5 seconds. A yellow flag warns of a shorter local incident.

Soft, hard and full wet tyres change braking, grip and wear. Automatic chooses tyres for conditions at the start and at service. The dynamic weather setting brings a rain front across the track, then clears. The water remaining in each lane affects grip and reflects light. Repeated passes clear a line that can refill in rain. The tyre footprint and grip vary smoothly across the edge of the drying line.

GameController supports compatible gamepads and racing wheels. A wheel's right paddle activates boost. Available effects include controller haptics, DualSense trigger resistance and steering damping on supported wheels. Feedback depends on the device and driver. The audio mix includes a recorded engine layer, synthesized revs and gears, positional rivals, weather, crowd and an offline race engineer.

## Graphics and simulation

- **Adaptive 120** requests up to 120 Hz while racing and adjusts the internal resolution. It reserves more GPU time for mirrors, woodland, split screen and rain. The minimum dynamic scale is 55% of each display dimension. Multisampling stays enabled as resolution changes. Menu and paused refresh rates are lower.
- **Native** renders at the full window resolution. **Performance** limits the pixel count, skips multisampling and omits planar road reflections. Turn off motion blur for sharper edges at speed.
- Temporal anti-aliasing combines eight subpixel positions over successive frames. The renderer accounts for the camera and each car’s motion, checks depth and clips the old colour to the local range. It discards previous views on camera cuts, restarts and resolution changes. Split screen keeps separate histories.
- The renderer uses linear HDR internally and tone maps to sRGB. It combines shadow maps, local reflections, road reflections, screen-space shading, dynamic time of day, motion blur based on camera and car transforms, and separate rear-facing mirror views.
- Physics runs at 120 ticks per second. Each tyre has its own load, slip, temperature, wear, braking and suspension response. Courses share their height and banking data with the renderer. The steering rack has a travel rate, with different angles for the inner and outer front wheels. Tyre slip and speed drive smoke and marks. Water and the surface beyond the kerb affect grip.
- The 22 numbered liveries use an original common chassis with 11 variations in nose, sidepod and engine cover geometry. The in-game cars are approximations. The team names, chassis designations and driver records describe the field, with anonymous helmeted figures in the cars. The simulation uses track-relative motion, steering assistance and guided spin recovery. Oriented collision shapes and the impact location drive momentum transfer, yaw, bent wings, tyre damage and debris. Steering against a spin can change the outcome. The damage model approximates crumpling at four corners. There is no structural fracture or rollover simulation.
- Marshals and pit crews use animated 3D geometry. The front rows use shaped panels with individual fan artwork. Groups shift their weight and react as the cars pass. Seated rows and trees also use textured artwork. Some crowd and tree patterns repeat.

## Building and testing

Run `./build.sh` to compile and locally sign the app. The Metal shaders compile on the device at launch. To rebuild the bundled meshes, first run `npm ci --prefix tools`, then `node tools/canopy.cjs` for the smaller trees and `node tools/bake.cjs` for all four scenes. Use `node tools/bake.cjs 3` to rebuild only Monza. The offline tools use Three.js and Canvas. The installed app has no JavaScript runtime, browser or local server.

The grid data lives in `tools/grid26.json`. Run `node tools/entries.cjs` to generate `native/Grid.swift` after a change. Rebuild the scenes to update paint and signage. The weekend test checks the grid and photo gallery.

The regression scripts in `tests` include `run-monza.sh`, `run-impacts.sh`, `run-race.sh`, `run-dynamics.sh`, `run-sessions.sh`, `run-career.sh`, `run-link.sh` and `run-weekend.sh`. The link tests use only loopback. For an offscreen Metal test use `tests/run-renderer.sh 7680 2160 3` for Monza. The optional last argument is the course index, with 0 for Riviera, 1 for Mont Azure and 2 for Cap Soleil.

For real presentation timing use the command below. It runs an automated muted race and leaves settings and records alone. Omit `--background` to watch. Set `--players 2` for split screen or use `--crash-test --seconds 6` in place of the drive and duration arguments to check an impact and restart.

```sh
"APEX Riviera.app/Contents/MacOS/Apex" --bench --background --full --players 1 --drive --quality 0 --camera 2 --surface 0 --light 1 --circuit 3 --seconds 108
```

### Steering checks in 2.2.1

The weekend test drives the Monza straight using the keyboard input path. It checks both directions, three tap durations, three starting speeds and dry and wet conditions. It also checks light steering near each kerb and intentional changes of direction.

With a 300 ms Progressive keypress starting at 270 km/h on the dry straight, the previous car moved back 21 cm after reaching its widest point. The patched car settled 1.69 m to the side of its original path with less than 1 mm of return travel. Peak opposite front-wheel angle fell from 5.7° to 1.3°. This test isolates the car from traffic, kerbs and wall impacts.

### Local performance measurements for 2.2

The test machine uses an Apple M4 Max and a 7680 × 2160 display at 120 Hz. The table shows actual Metal presentation timestamps for the 2.2 app in muted, automated, display-sized windows. The internal resolution varies with GPU load. A long interval exceeds 12.5 ms. Background work, power and window visibility affect results.

| Adaptive 120 | Time | Sampled internal resolution | Mean FPS | Long intervals |
| --- | ---: | --- | ---: | ---: |
| Monza, dry cockpit, final build first chicane | 23.59 s | 6066 × 1706 | 119.11 | 10 |
| Monza, dry cockpit, full lap and start of lap two | 107.94 s | 4224 × 1188 to 6066 × 1706 | 115.92 | 369 |
| Monza, dry cockpit, start and first chicane | 23.74 s | 4914 × 1382 to 6066 × 1706 | 117.55 | 57 |
| Riviera, cockpit, wall impact and restart | 5.71 s | 5600 × 1575 to 6914 × 1944 | 99.15 | 97 |

The longer run covered 6.48 km with no repeated car positions in 2,510 corner updates. The first row uses the 2.2 release. The remaining runs preceded a final keyboard and D-pad reversal adjustment. The automated driver supplies steering directly and bypasses those inputs. The restart kept camera 2 and cleared impact and yaw. The offscreen native-resolution test completed four single-player laps and one split-screen lap. Median and 95th percentile GPU times were 5.56 and 7.52 ms for solo, and 9.61 and 13.82 ms for split screen. These measurements exclude the display and app overhead.

Monza checks covered 120,020 contact heights, 648,160 scenery vertices and 8,128 interpolated camera positions in turns with no repeated positions. Collision checks covered both barriers, side contact, a rear impact and restarts in four cameras. The tests also covered steering taps at 60, 120 and 240 Hz, left-to-right and right-to-left reversals from 30 through 240 Hz, countersteering, repairs, a 22-car tyre change in rain, all four championship rounds and replay seeking.

The LAN and direct-IP tests used two local clients on the same Mac. Internet play, a second physical Mac, wheel feedback and gamepad effects still need hands-on verification.

## Credits

- The 2026 field follows the [FIA Monaco entry list, page 30](https://www.fia.com/sites/default/files/media_kit_2026_gb_03.06_1.pdf#page=30) and [Formula 1’s list of driver numbers](https://www.formula1.com/en/latest/article/all-the-2026-f1-driver-numbers-confirmed-in-full.5rh7o9mPntG7NerzVk9onc). See also the [FIA’s 2026 rule refinements](https://www.fia.com/news/refinements-2026-fia-formula-1-regulations-agreed-all-stakeholders). This is an independent game. The race dynamics and car models use estimates and original geometry.
- The gallery features [2026 Chinese Grand Prix](https://commons.wikimedia.org/wiki/Category:2026_Chinese_Grand_Prix) photographs by Liauzh, including [Ferrari number 16 during qualifying](https://commons.wikimedia.org/wiki/File:2026_Chinese_GP_-_Ferrari_-_Charles_Leclerc_-_Qualifying.jpg), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [Photography](assets/Photography) includes a credit file for each photograph. The gallery includes source and license links.
- The MIT grant and copyright for Monza are included in `assets/MIT-Monza.txt`. See also the [circuit plan](https://www.monzanet.it/wp-content/uploads/2024/11/autodromo-monza-B-lH98nlzn5PcYr-1.pdf.pdf) and [elevation comparison](https://www.formula1.com/en/latest/article/highs-and-lows-which-f1-track-has-the-most-elevation-changes-.7I9JEcBw3R2AqXbnJ6hyvc).
- CC0 surfaces include [Asphalt Track](https://polyhaven.com/a/asphalt_track), [Asphalt Pit Lane](https://polyhaven.com/a/asphalt_pit_lane), [Grass Ground](https://polyhaven.com/a/grass_ground) and [Gravel Floor 02](https://polyhaven.com/a/gravel_floor_02). Tree branches use [paramecij’s CC0 photographs](https://opengameart.org/content/paramecijs-vegetation-base-texture-pack). Mature tree cutouts and the seated and standing spectators are generated artwork. See `assets/Surfaces.txt`.
- Poly Haven CC0 assets include [Industrial Sunset](https://polyhaven.com/a/industrial_sunset_puresky), [Kloofendal 38d Partly Cloudy](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky), [Kloppenheim 01](https://polyhaven.com/a/kloppenheim_01_puresky) and [Clean Asphalt](https://polyhaven.com/a/clean_asphalt).
- The engine mix includes a processed excerpt of [motor.wav by lmnmrn](https://freesound.org/people/lmnmrn/sounds/197219/) under CC0. Details are in `assets/CC0-Motor.txt`.
- Barlow and Barlow Condensed use the SIL Open Font License in `assets/OFL-Barlow.txt`. Three.js uses the MIT license in `LICENSE-three`.
# f1-mac-apex-riviera
