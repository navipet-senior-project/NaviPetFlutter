# Indoor AR floor evidence (Flutter side)

Flutter opens the Unity camera after checking camera permission and minting an
AR token. The launch has no floor question or barometer hold. Unity detects
the current floor on-device from room signs, pressure changes and the localized
pose. The updated Unity runtime retries localization in AR and lets the user
leave with **Exit**. If an older runtime returns `localizationFailed`, Flutter
shows a message and returns to the previous screen or map.

## What is sent

Destination and localize requests use bridge schema version 2. Flutter sends no
starting floor, pressure summary or boot-clock stamp. The `floor` field describes the destination or
room context and is optional for localize requests. See the [Unity spec](https://github.com/navipet-senior-project/NaviPetUnity/blob/docs/indoor-floor-route-spec/SPEC.md#floor-fusion)
for floor detection and localization hints.

## Debug pressure recorder

The debug-only recorder still reads the barometer via `sensors_plus` and can
export recordings for local measurements. It does not feed Indoor AR. See the
[debug recorder instructions](../README.md#wave-d-floor-pressure-measurements).
