# Spec: Touch controls

## Purpose

Lets the player of any game on this addon walk on a phone, and uses the phone's whole screen.

## Requirements

### Requirement: Thumb stick

On a phone, `TouchStick` SHALL show a thumb stick where a finger lands, and press the `ui_*` actions for the nearest of the eight directions the finger points in.

#### Scenario: Walking

- **WHEN** a finger lands and slides to the right
- **THEN** the stick shows where the finger landed, and a `PlayerEntity` walks right as with the arrow key

#### Scenario: Straight lines

- **WHEN** the finger points 20 degrees off a straight line
- **THEN** the player still walks straight along it

#### Scenario: Letting go

- **WHEN** the finger lifts, or the app loses focus
- **THEN** the stick releases its actions and hides

#### Scenario: A second finger

- **WHEN** another finger lands or moves while the first is down
- **THEN** the stick goes on following the first

### Requirement: Full phone screen

On a phone, `ScreenFiller` SHALL fill the screen at the largest whole number of screen pixels per game pixel that fits the project's own viewport size, showing more of the level instead of black bars.

#### Scenario: A wide screen

- **WHEN** a 640 x 480 project opens on a 2400 x 1080 screen
- **THEN** it draws 1200 x 540 game pixels, each two by two, with no bars

#### Scenario: The screen's size changes

- **WHEN** the phone turns or hides its bars while the game runs
- **THEN** the picture is fitted to the new size

### Requirement: Nothing on a PC

Without a touch screen, `TouchStick` and `ScreenFiller` SHALL remove themselves and leave the window alone, unless the game is started with `-- --touch`.

#### Scenario: A PC

- **WHEN** a scene with both nodes runs on a PC without `-- --touch`
- **THEN** neither node is left in the scene, and the window's size is unchanged
