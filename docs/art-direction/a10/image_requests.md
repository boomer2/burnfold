# A-10 image requests (reference / concept only)

Use these as painted references for the next ship-art pass. All art must be original
(no copying of FTL, The Expanse or BSG designs). Palette: "Cold Signal" in
docs/ART_DIRECTION.md (gunmetal #3A424C / #5A6570, deck #1A1F28, cyan #40CEE0,
amber #F0A830, emergency red #E83C30, CRT green #60D25C). Grounded used-future
navy, ballistic weapons only, no energy beams, no lasers.
Generate each one as its own image. Write the output to /workspace/art-dir/concept/
and add the file to art/source_ai/ with its sha256.

1. **Sparrow, top-down hull (player).**
   - Prompt: "Top-down orthographic pixel-art spaceship hull. Small navy frigate-corvette, blunt wedge prow pointing up, twin fusion engine bells at the stern with blue-white glow, short swept stern fins. Panelled gunmetal-blue armour plates with seams, rivets, vents and access hatches. A faded signal-red livery band near the prow. Used, weathered, grounded hard sci-fi. Key light from the top-left with a crisp dark outline. Flat dark navy background. No text, no logos."
   - Size: 640x384, 1 px = 1 px, no anti-aliasing. View: straight top-down.
2. **Smuggler runner, top-down hull (enemy).**
   - Prompt: "Top-down orthographic pixel-art civilian freighter-runner. Boxy hull with two side cargo nacelles and a single large engine bell with an amber-white glow. Warm grime-brown and olive plating with rust streaks and patched panels. Amber hazard livery stripe near the prow. Key light from the top-left with a crisp dark outline. Flat dark background."
   - Size: 640x384. View: straight top-down.
3. **Room interiors sheet, top-down 3/4.**
   - Prompt: "Pixel-art top-down cutaway room tiles for a grounded navy warship, 32 px grid, 3/4 view with short wall front faces. Make ten small rooms, each 4x3 cells: bridge with a console row and chart table; railgun breech with a capacitor bank and shell hoist; PDC magazine with ammo-can racks; reactor with a containment ring and cyan core glow; main drive plenum; radiator fin bank; fold-drive coil lattice; escape pod hatch; brig cells; life-support pumps and pipes. Diamond-plate floors and gratings. Light from the top-left, with ambient occlusion in the corners."
   - Size: 1024x768. Palette as above.
4. **Machine sprites close-up.**
   - Prompt: "Pixel-art props, 3/4 top-down, each on a 32x32 or 64x32 footprint. Railgun breech block, twin-barrel PDC turret, reactor core housing, drive turbopump, radiator panel, bridge console, life-support scrubber, brig door, escape pod. Gunmetal with cyan, amber and green status lights. Top-left light, 1 px dark outline."
   - Size: 768x512, on a transparent or flat magenta background.
5. **Space backdrop plate.**
   - Prompt: "Pixel-art deep-space background, 640x360. Muted dust nebula in desaturated teal and rust, dark dust lanes, sparse small stars, a few with 1 px cross glints. Low contrast so ships read in front of it. No planets and no bright colours. Tileable horizontally."
   - Size: 640x360.
