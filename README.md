# Forged Together â€” independent LAN alpha 5

Requires Framework 0.1.29 or later. Unsupported game versions disable startup and show a main-menu flag. Use Framework 0.1.33 for Bleeding Edge 27260555.


Forged Together is its own mod. It requires configured UE4SS and Bladesong Mod Framework 0.1.29 or newer. **ForgeExpanded is optional.**

By itself, Forged Together provides the Creative-menu lobby, private invites, participant list, readiness, host start, persistent lobby/Forge connection, and floating camera markers with player names. Players can work on their own local swords while seeing each other's cameras. Forged Together does not synchronize native blade shaping, materials or abilities in this alpha.

When ForgeExpanded 0.1.0-preview.15 or newer is also installed, its optional provider adds shared sword builds and synchronized position/rotation, with one editor per sword. ForgeExpanded remains usable without Forged Together. The provider exchanges detached JSON data with the session; the network connection and camera renderer always belong to Forged Together.

## Downloads and install

- `ForgedTogether_0.1.0-alpha.5_Runtime.zip`: Forged Together only. Requires existing Framework 0.1.29+ and UE4SS. Contains no ForgeExpanded mod files.
- `ForgedTogether_0.1.0-alpha.5_WithFramework_Runtime.zip`: Forged Together and its required Framework. Still contains no ForgeExpanded mod files.
- `ForgeExpanded_0.1.0-preview.28_Runtime.zip`: independent ForgeExpanded. Its stable folder/mod ID is still MultiBlade so existing saves and builds remain compatible.
- `*_Package.zip`: the equivalent portable BMF/Vortex installer archives.

Close Bladesong. Extract the chosen Runtime ZIP into the Steam Bladesong install folder, merging the Bladesong folder. Preserve personal Data folders and saves. If mods.txt explicitly disables a component, enable it. Keep Keybinds last. To upgrade from alpha 2, update ForgeExpanded as well if you want its optional integration; old alpha 2 owns the session in the wrong mod and must not be mixed with alpha 3.

Both players need the same Bladesong executable and this alpha version. Framework 0.1.33 contains the native compatibility port for Bleeding Edge 27260555. This alpha uses relay protocol 2. Lobby and shared-build gameplay on a second PC still require live validation.

## Lobby and camera presence

1. The host runs `ue4ss/Mods/ForgedTogether/Start Host LAN.cmd`. Hosting requires Node.js 22 or newer. Guests do not need Node.js. Keep the relay window open.
2. Open **Creative â†’ Forged Together**, enter your name and choose **Create lobby**. Share the complete guest invite shown in the lobby.
3. Guests paste it and choose **Join lobby**, then **Ready / not ready**.
4. The host chooses **Start Forge**. Choose a local starting sword and **Enter Forge**. In standalone presence mode, each player keeps their own local sword.
5. Other players appear as camera-shaped wireframes with names above them. Move your views apart if the cameras start in the same position. Markers never create collision or intercept clicks. Your own marker is hidden; stale or disconnected markers are removed.

Leaving the Forge returns to the lobby while keeping your connection. Use **Leave lobby** to disconnect. A host disconnect closes the room for everyone. The relay holds session state in memory only.

## Optional ForgeExpanded shared builds

Install the separate ForgeExpanded mod on players who want shared builds. In the Forge, expand Forged Together in its left-hand tab. Host this build, join a shared lineup, acquire/release swords, publish changes or disconnect there. To open a saved multi-sword group, create/start the lobby, then open the group from the ForgeExpanded folder tab.

Guests replace their current Forge lineup with the shared build, so save local work first. The game sharing service must be reachable for Magic Words. Select **Edit selected sword** before using the gizmo or Transform controls. Final positions are acknowledged before releasing a sword. Native blade shaping, abilities, materials, adding/removing swords and row/circle rearrangement pause during the shared-placement session.

The provider preserves final detached poses when returning to the lobby and loads fresh local geometry on reopening. Disconnect before using **Save ForgeExpanded build** to save the result locally. Closing the game or losing the network cannot guarantee delivery of an unacknowledged edit.

The relay accepts eight players and 128 shared swords. ForgeExpanded's local cap defaults to 32; adjust MultiBlade/Scripts/settings.lua on every participating PC for larger shared builds. Players without the provider can still join for lobby/camera presence, but their local swords are not part of the shared build.

## Private LAN

The normal host command listens on TCP 38766 for a private LAN. No firewall or router settings are changed automatically. There is no encryption, UPnP, public lobby directory or Internet matchmaking. Windows may ask whether to allow hosting on your private network. If a VPN/virtual adapter is advertised, use the host PC's reachable LAN IPv4 in the invite.

Treat the guest invite as a private room credential. Keep ForgedTogether/Data/relay.json private; it also contains the host key. Each relay launch generates new credentials. Only camera poses, player names, readiness, shared sword data and session controls are sent; there is no microphone, video or screen capture.

## Verification

Regression checks boot the real standalone main/service with ForgeExpanded absent and reject all attempts to read ForgeExpanded files. Optional-provider checks cover detached caches, ownership, asynchronous export/import, replicated poses and closing the provider. Existing relay/native two-client, lobby, camera, shared-build and Framework preservation checks are retained.

Alpha 2's lobby, named camera display, cleanup, lobby/Forge transitions and shared sword reload were verified in-game on 26945672. Alpha 3's independent ownership and optional integration still need live checks after installing. A second running game on another PC remains necessary for two-PC gameplay validation.

## Disable separately

Disable ForgedTogether and restart to keep ForgeExpanded in single-player mode. Disable/remove ForgeExpanded and restart to keep Forged Together's lobby and camera presence. Neither mod's Data folder or existing Creative saves need deletion.

## Development checkout layout

The development and packaging scripts use sibling checkouts in a common workspace: `MultiBlade` (ForgeExpanded), `ForgedTogether`, `GitHub/BladesongModFramework`, and `GitHub/BladesongSDK`. Clone the repositories into those locations before running the scripts. Player downloads are the Runtime ZIP release assets; source checkouts omit compiled native DLLs.
