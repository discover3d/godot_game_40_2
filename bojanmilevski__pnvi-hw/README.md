# VIDEO GAME PROGRAMMING HOMEWORK

- This homework is for my "Video Game Programming" Course in the winter semester of 2024/2025
- Requires Godot 4.3

## SCREEN RECORDING

[screen_recording.webm](https://github.com/bojanmilevski/pnvi-hw/blob/main/res/screen_recording.webm?raw=true)

## EXPLANATION

## SHORT SUMMARY

- First person
- Jumping
- Sprinting
- Collecting beach-balls
- Collisions
- Timer
- Score
- "Game Over" screen (win/lose)
- Restart game

### PLAYER

- First person view.
- Move the player with `W`, `A`, `S`, `D`.
- Move the camera with your mouse.
- Jump with `Space`.
- Sprint with `Left Shift`.
- Head bobbing implemented.

### COLLECTIBLES

- The point of the game is to collect all colorful beach-balls that are scattered throughout the map before the time runs out.
- You have 90 seconds to collect all 10 beach-balls.
- The beach-balls' spawn locations are determined randomly at the start of the game.
- The beach-balls have a nice hovering and spinning animation in order to help you notice them better.
- There is a change that beach-balls spawn inside terrain/obstacles, making searching more fun (or not).

### SPRINTING / STAMINA

- You are able to sprint by holding `Left Shift`, **but only for a limited amount**.
- A sprint meter is shown on the bottom of the screen to indicate your stamina level.
- Restoring stamina starts as soon as you stop holding the `Left Shift` key
- Once your sprint meter drops to `0%`, you stop sprinting, but you can keep walking.
- If you keep holding the sprint key while your stamina is at `0%`, you will not restore stamina. This is to ensure that you don't spam sprint all the time.

### ENVIRONMENT

- The Minecraft park environment borrowed from [this page](https://sketchfab.com/3d-models/trailer-park-3703c4cba0ec451582edb70d868c5737).
- Huge thank you to user [Elbolilloduro](https://sketchfab.com/Elbolilloduro) on [Sketchfab](https://sketchfab.com) for the provided resources.

### COLLISIONS

- The player collides with the beach-balls, the ground and the invisible walls around the environment that keep the player from falling.
- Object and other terrain collision have not been implemented, due to time constraints.
  - Implementing around 40+ `CollisionShape3D`s would've taken a lot of time to model.
  - Does not break the game.

### GAME OVER SCREEN

- If you collect all beach-balls before time runs out, you get a victory screen.
- If time runs out, and you have not collected all beach-balls, a defeat screen appears.

### RESTARTING GAME

- You are able to restart the game at any moment by pressing `R`.
- When the game finishes, you are prompted to press `R` to play another round.
  - Remember: the beach-balls' locations are generated randomly each game!

## GODOT FEATURES USED

- `signals`
- `Node3D`
- `Control`
    - `Panel`
    - `Label`
- `Light`
- `WorldEnvironment`
    - `Skybox`
- `CharacterBody3D`
- `StaticBody3D`
- `CollisionShape3D`
- `Timer`
- `MeshInstance3D`
- `Camera3D`

## LICENSE

This software is licensed under the [GPL v3.0 License](https://www.gnu.org/licenses/gpl-3.0.en.html).
