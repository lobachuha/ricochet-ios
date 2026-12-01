# Opening recoil and pistol scale

## Intent

Reduce the current pistol size by 10% and make the first moments of a round less vulnerable to an immediate opening kill while keeping the rest of the duel familiar.

## Goals

- Change the shared pistol scale from 1.4 to 1.26 so sprites, collision boxes, and muzzle effects shrink together.
- Block player firing for the first 0.45 seconds after each round starts.
- Give each duelist's first shot in a round a 50% stronger recoil impulse; later shots use the current 336 impulse.
- Preserve bullet speed, trajectory, gravity, and the remaining match rules.

## Approaches

- Increase recoil on every shot. This is simple, but changes the whole match and cannot prevent an immediate hit by itself because bullets keep their launch velocity.
- **Selected:** slightly reduce the shared pistol scale, briefly block opening player fire, and strengthen only each side's first shot. This addresses the opening exploit while limiting the balance change to the opening moments.

## Constraints and implementation calls

- The game remains SwiftUI plus SpriteKit with the existing shared physics model.
- The first-shot boost is 1.5x the existing recoil impulse. Each duelist gets one boosted shot per round.
- The player-only opening delay is measured on the scene's game clock, so pausing the game does not consume it. The bot's existing shot delay is unchanged.
- Add core checks for scale, first-shot recoil and subsequent-shot recoil. Verify the opening delay is wired into the player input guard and resets each round.

## Non-goals

- No change to bullet speed, gun damage, match scoring, or later-shot recoil.
- No change to pistol art or its colors.
