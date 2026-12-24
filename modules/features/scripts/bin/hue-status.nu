#!/usr/bin/env nix-shell
#! nix-shell -i nu -p nushell openhue-cli
# hue: Hue state and quick actions for the bar widget. Run as-is: ./hue-status.nu
#   ./hue-status.nu                       one line of JSON: rooms, lights, scenes
#   ./hue-status.nu toggle "Bedroom"      room off if any light is on, else on
#   ./hue-status.nu scene "Bedroom" "Relax"   activate a scene in a room

def state [] {
    let lights = (
    openhue get light --json | from json | each {|l| {
      id: $l.Id
      name: $l.Name
      room: ($l.Parent.Parent.Name? | default "Unknown")
      on: $l.HueData.on.on
      brightness: ($l.HueData.dimming.brightness? | default 0 | math round)
    }}
  )

    let scenes = (
    openhue get scene --json | from json | each {|s| {
      name: $s.Name
      room: ($s.Parent.Name? | default "Unknown")
      active: (($s.HueData.status?.active? | default "inactive") != "inactive")
    }}
  )

    let rooms = (
    $lights | get room | uniq | each {|r|
      let ls = $lights | where room == $r
      {
        name: $r
        on: ($ls | any {|l| $l.on })
        on_count: ($ls | where on | length)
        total: ($ls | length)
        brightness: ($ls | get brightness | math avg | math round)
        scenes: ($scenes | where room == $r | select name active)
      }
    }
  )

    {
        rooms: $rooms
        lights: $lights
        on_count: ($lights | where on | length)
        total: ($lights | length)
    }
}

def main [] {
    state | to json --raw
}

def "main toggle" [room: string] {
    let r = (
        state
        | get rooms
        | where name == $room
        | first
    )
    if $r.on { openhue set room $room --off } else { openhue set room $room --on }
}

def "main scene" [room: string, name: string] {
    openhue set scene $name --room $room
}
