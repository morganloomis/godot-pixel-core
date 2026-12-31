# Spec: Tile floor shadows

## Purpose

Lets the shadows of `IsoGroundShadow` casters fall on a lit tile floor with the right amount of dark on every tile.

## Requirements

### Requirement: Lit tiles can receive shadows

`LitTileMapLayer` SHALL have a `receive_shadows` setting, off by default. With it on, a tile in full shadow SHALL lose exactly the light that is blocked, scaled by `iso_shadow_strength`, and keep its ambient.

#### Scenario: Light and dark tiles

- **WHEN** a light tile and a dark tile are both in full shadow at strength 1
- **THEN** each looks as it does with that light switched off

#### Scenario: A light held close

- **WHEN** the light is nearer to the caster than the caster is tall
- **THEN** the shadow has the length the geometry gives, and is not cut off at a square

#### Scenario: Setting left off

- **WHEN** `receive_shadows` is off
- **THEN** the layer looks as it did before the setting existed

### Requirement: No double shadow

While a layer that receives shadows is in the scene, `IsoGroundShadow` SHALL draw no overlay and SHALL still cast onto tiles, walls and props. Without such a layer it SHALL draw its overlay.

#### Scenario: Layer removed

- **WHEN** the only receiving layer leaves the scene
- **THEN** the overlays are drawn again

### Requirement: Shadows hold under a camera

Shadows on tiles, walls and props SHALL stay at the same place in the world when a camera moves or zooms.

#### Scenario: Moved camera

- **WHEN** a camera shows the same caster and light from another spot or at another zoom
- **THEN** the shadow covers the same ground, and raised receivers are dark below the same height

### Requirement: Only the caster is searched

The shadow search SHALL be limited to the part of the way to the light that lies over the occupied part of a caster's cell. A caster published without that part SHALL still cast, searched over its whole cell.

#### Scenario: Pixels out of reach

- **WHEN** a tile's way to the light passes no caster
- **THEN** the caster's sheet is not read for it
