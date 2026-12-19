# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Generates the petting animation assets of Apartment Companions as WolvenKit JSON (issue #147).

    python make_scene.py --build <work dir>         writes <work>/json/<resource path>.json for both resources
    python make_scene.py --check <generated> <reserialized>
                                                    compares the generated JSON with WolvenKit's re-serialization
                                                    of the built CR2W files (handle numbers ignored)

Everything here is written from scratch with this mod's own values. Only resource paths, node references, record
names and clip names of the base game are *referenced* (like a script calls a game function); no data is copied
from a game scene. build.ps1 turns the JSON into CR2W with WolvenKit.CLI and packs ApartmentCompanions.archive.

Resources:

* ``mod\\apartment_companions\\quest\\apco_pet.questphase``, injected by ArchiveXL into the root quest
  (``ApartmentCompanions.archive.xl``; ArchiveXL wraps it in a phase node fed from the quest's start node into the
  input socket ``In1`` and force-starts it on load). Graph: In1 -> wait until fact ``apco_pet_scene_request`` >= 1
  -> (a ping: see below) -> set ``apco_pet_scene_stage`` = 0 -> set ``apco_pet_scene_started`` = 1 -> the scene, and in parallel a
  ``TIMEOUT_S`` timer. Whichever ends first cuts the other (a cut scene ends and gives the cat back to its
  community); the timer path also adds 10 to the stage. Then set request 0 and started 0 and back to the wait.
  The script (PetScene.reds) sets ``apco_pet_scene_version`` and the request and reads "started" and "stage".
  A request of PING is only a ping: the phase sets ``apco_pet_scene_ready`` = 1 and the request back to 0 and waits
  again. The script pings on every load and shows no Pet prompt until the phase has answered (no ArchiveXL or no
  archive: no answer, so no prompt).
* ``mod\\apartment_companions\\scenes\\apco_pet_cat.scene``: actors Nibbles (taken from the flat's community
  ``#q003_nibbles``, entry ``Nibbles``) and V. Start -> stage 1 -> a binary tree of fact conditions on
  ``apco_pet_scene_version`` (">= n", six levels) -> one of VERSIONS sections with the game's synced pet-cat clip pair
  -> stage 2 -> end. The stage fact tells the debug log how far the scene got: 0 never entered, 1 entered but no
  section finished, 2 finished; +10 = stopped by the timer.

Placement (issue #147, sixth build). The two clips of the synced pair share one origin. Measured from the clips
(own glTF reader on WolvenKit's export; origin = the cat's root, the cat faces +Y, +X is its right): the cat clip
sits on its root with its back (spine_03) at CAT_BACK; V's root starts on the origin with V's body drawn beside it
(V's eyes at V_START, on the cat's left); V's right hand strokes right above CAT_BACK; from 3.83 s V's root moves
under V's body, so at the clip's end V stands where V's eyes started. Like the game's own pet-cat and iguana scenes:

* the cat's event has root motion off and a mounted Global marker: the cat plays where it lies and never moves
  (fifth build, confirmed in game: a cat in a workspot even keeps its own pose, e.g. curled up in the basket);
* V's event has root motion on, placement Blend and the cat entity as origin: V glides from where V stands to the
  clip's start within the blend-in, plays the whole clip and ends on its petting spot. The clip is never cut;
* V's event drives the first-person camera like the game's own: FPP control on, tier 4 FPP cinematic with empty
  hands, camera blend CopyPitch_CopyYaw over 1 s, parallax in camera space, and per-gender camera transition
  parameters (CAMERA_IN, CAMERA_OUT).

The fifth build aimed V's hand at the sit clip's back behind the cat's root and snapped V to the floor under V's
spot. In game the cat lay curled up in the laundry basket (its back 0.18 m to the right of its root and 0.06 m
high) and the floor ray under V's spot hit the basket's rim: the hand stroked the air behind and above the cat. The
sixth build therefore has one section per (direction, pose), VERSIONS in all:

* pose j (POSES): where the cat's back is in its own frame in the game's cat idle clips (own measurement of the
  referenced clips). V's origin is moved so that the clip's CAT_BACK lands on the pose's back, and lowered or
  raised by the difference in height (V's event has Z snapping off, so V's height comes from the cat's root);
* direction k: V's side of the clip pair turned by k * 360 / DIRECTIONS degrees around that back.

The script measures the cat's back (its spine_03 slot), picks the nearest pose and the direction towards V, checks
the way to the spot (collision, floor, room) and sets ``apco_pet_scene_version`` = k * len(POSES) + j before the
request (ApcoLogic.PetAnimVersion; must match CAT_BACK, V_START, DIRECTIONS and POSES here).
"""

from __future__ import annotations

import json
import math
import os
import sys

# ---------------------------------------------------------------------------------------------------- own values

REQUEST_FACT = "apco_pet_scene_request"
STARTED_FACT = "apco_pet_scene_started"
STAGE_FACT = "apco_pet_scene_stage"
VERSION_FACT = "apco_pet_scene_version"  # the section to play (0 .. VERSIONS - 1), set by the script before the request
READY_FACT = "apco_pet_scene_ready"      # set to 1 by the phase when it is pinged (the script resets it on load)
PING = 2                                 # a request with this value only pings the phase (sets READY_FACT)
TIMEOUT_S = 15                 # real seconds until the phase cuts a scene that did not end (the section is 5.6 s)
TIMEOUT_STAGE = 10             # added to the stage fact when the timer cut the scene

PHASE_PATH = "mod\\apartment_companions\\quest\\apco_pet.questphase"
SCENE_PATH = "mod\\apartment_companions\\scenes\\apco_pet_cat.scene"
ENTRY = "apco_pet_in"
EXIT = "apco_pet_out"

# The synced clip pair (base game anims, referenced by name). The "01" pair has a female V body version too.
PLAYER_CLIP = "synced__pet_cat__01_man_player_1"
CAT_CLIP = "synced__pet_cat__01_cat__sit__01"
CLIP_MS = 5633                 # clip length (both clips 5.63 s); played whole
SECTION_MS = CLIP_MS
V_BLEND_IN = 1.0               # V glides onto the clip's start meanwhile (root placement Blend uses the blend-in)
V_BLEND_OUT = 0.5
CAT_BLEND_IN = 0.5
CAT_BLEND_OUT = 0.5
CAMERA_BLEND = 1.0             # first-person camera blend in and out (s)

# Geometry of the clip pair in the cat's frame (metres; x = the cat's right, y = its forward, z = up from the cat's
# root), own measurement of the referenced clips, rounded. Must match ApcoLogic.PetAnimBackX/Y/Z and PetAnimStartX/Y.
CAT_BACK = (0.0, -0.20, 0.21)  # the cat's back (spine_03) in the sit clip; V's right hand strokes right above it
V_START = (-0.63, -0.30)       # V's eyes at the clip's start = V's root at its end (within 3 cm)
DIRECTIONS = 12                # V's side of the clip pair turned by 30 degrees each; ApcoLogic.PetAnimDirections
# The cat's poses in the game's cat idle clips (cybercat.anims), in the cat's own frame, own measurement of the
# referenced clips, rounded (a sleeping cat breathes about 1 cm): its spine (spine_03, to recognise the pose from the
# cat's spine slot in game) and where V's hand strokes it (the clip's CAT_BACK lands there). Usually right above the
# spine; a cat asleep on its side has the top of its flank 6 cm towards its belly. Must match ApcoLogic.PetAnimPose*
# and PetAnimHand*.
POSES = [
    ("sit", (0.0, -0.20, 0.21), (0.0, -0.20, 0.21)),       # cat__sit__01 and the scene's own sit clip
    ("stand", (0.01, -0.04, 0.22), (0.01, -0.04, 0.22)),   # drinking, cat__scratching__01, cat_clearing_his_body
    ("lie", (0.08, -0.05, 0.12), (0.08, -0.05, 0.12)),     # cat__lie__01
    ("sleep", (0.18, -0.04, 0.06), (0.12, -0.04, 0.07)),   # cat__sleeping__01/02: curled up on its right side
]
VERSIONS = DIRECTIONS * len(POSES)

# First-person camera transition of V's clip, per gender (both V bodies share the clip's geometry): where the
# camera looks (pitch, yaw, roll in degrees, relative to the clip's frame) over the camera blend-in (first second,
# BLEND_IN_SAMPLES) and over the last second (END_SAMPLES), as keyframes (fraction of that second, angles) that are
# interpolated linearly. Own measurement of the referenced clip (its camera joints), rounded to whole degrees.
CAMERA_IN = [(0.0, (-62, -54, 0)), (0.5, (-65, -65, -8)), (1.0, (-71, -86, -24))]
CAMERA_OUT = [(0.0, (-18, -18, 0)), (0.5, (-1, -4, 1)), (1.0, (0, 0, 0))]
BLEND_IN_SAMPLES = 20
END_SAMPLES = 21
GENDER_MASKS = (2, 1)

ANIMS_DIR = "base\\animations\\quest\\main_quests\\part1\\q115\\q115_02a_ripperdoc_death\\"
# (path, isOverride, priority, clip names used from it). The female body set overrides the male one for a female V
# (same clip name, lower priority); the cat's set is an override on the cat's own animation setup.
ANIM_SETS = [
    (ANIMS_DIR + "synced\\synced__q115_02a_ripperdoc_death__man_player_1.anims", 0, 128, [PLAYER_CLIP]),
    (ANIMS_DIR + "body\\q115_02a_ripperdoc_death__player_female.anims", 1, 100, [PLAYER_CLIP]),
    (ANIMS_DIR + "synced\\synced__q115_02a_ripperdoc_death__cat.anims", 1, 128, [CAT_CLIP]),
]
PLAYER_SETS = [0, 1]
CAT_SETS = [2]

CAT_COMMUNITY = "#q003_nibbles"
CAT_ENTRY = "Nibbles"
# Where the scene is anchored: the game's own scene marker in V's flat, used by the vanilla cat scenes. Everything
# in this scene is placed relative to the cat, so the marker only has to exist.
SCENE_MARKER = "#q003_08_sm_stout"

CAT_ACTOR, PLAYER_ACTOR = 0, 1
NONE_ID = 4294967295
# Scene event ids are 64-bit and meant to be unique; ours: "APCO" in the high 32 bits, then a running number.
EVENT_ID_BASE = 0x4150434F << 32


def event_id(n: int) -> int:
    return EVENT_ID_BASE | (n << 16)


def performer(actor_id: int) -> int:
    """Scene performer id of an actor (actor id * 256 + 1)."""
    return actor_id * 256 + 1


def version_of(k: int, j: int) -> int:
    """Section (and fact value) of direction k and pose j."""
    return k * len(POSES) + j


def version_parts(v: int) -> tuple[int, int]:
    """(direction, pose) of version v."""
    return divmod(v, len(POSES))


def direction_turn(k: int) -> float:
    """Turn of direction k in degrees (counter-clockwise seen from above, like the game's yaw)."""
    return k * 360.0 / DIRECTIONS


def rotate(x: float, y: float, deg: float) -> tuple[float, float]:
    t = math.radians(deg)
    return x * math.cos(t) - y * math.sin(t), x * math.sin(t) + y * math.cos(t)


def version_origin(v: int) -> tuple[float, float, float]:
    """V's origin of version v in the cat's frame: the clip pair turned by direction_turn(k) and moved so that the
    clip's CAT_BACK lands where V's hand strokes pose j, and raised or lowered by the difference in height."""
    k, j = version_parts(v)
    px, py, pz = POSES[j][2]
    rx, ry = rotate(CAT_BACK[0], CAT_BACK[1], direction_turn(k))
    return round(px - rx, 4) + 0.0, round(py - ry, 4) + 0.0, round(pz - CAT_BACK[2], 4) + 0.0


def version_spot(v: int) -> tuple[float, float]:
    """V's petting spot of version v in the cat's frame (start of V's eyes, end of V's root)."""
    ox, oy, _ = version_origin(v)
    sx, sy = rotate(V_START[0], V_START[1], direction_turn(version_parts(v)[0]))
    return ox + sx, oy + sy


def camera_samples(keys: list, n: int) -> list[tuple[float, float, float]]:
    """n evenly spaced samples (first and last included) of the keyframes, linearly interpolated."""
    out = []
    for i in range(n):
        t = i / (n - 1)
        for (t0, a), (t1, b) in zip(keys, keys[1:]):
            if t0 <= t <= t1:
                f = (t - t0) / (t1 - t0)
                out.append(tuple(round(a[j] + (b[j] - a[j]) * f, 2) for j in range(3)))
                break
    return out


# ---------------------------------------------------------------------------------------------------- JSON helpers


class H:
    """A handle (pointer) to a CR2W object: written in full on first use, as a reference afterwards."""

    def __init__(self, data: dict):
        self.data = data


def emit(obj, ids: dict):
    if isinstance(obj, H):
        if id(obj) in ids:
            return {"HandleRefId": str(ids[id(obj)])}
        ids[id(obj)] = len(ids)
        hid = ids[id(obj)]
        return {"HandleId": str(hid), "Data": emit(obj.data, ids)}
    if isinstance(obj, dict):
        return {k: emit(v, ids) for k, v in obj.items()}
    if isinstance(obj, list):
        return [emit(v, ids) for v in obj]
    return obj


def cname(v: str) -> dict:
    return {"$type": "CName", "$storage": "string", "$value": v}


def noderef(v: str) -> dict:
    return {"$type": "NodeRef", "$storage": "string", "$value": v}


def tdbid(v: str) -> dict:
    return {"$type": "TweakDBID", "$storage": "string", "$value": v}


def respath(v: str) -> dict:
    return {"DepotPath": {"$type": "ResourcePath", "$storage": "string", "$value": v}, "Flags": "Soft"}


def document(root: dict) -> dict:
    return {"Header": {"WolvenKitVersion": "9.1.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2310,
                       "DataType": "CR2W"},
            "Data": {"Version": 195, "BuildVersion": 0, "RootChunk": emit(root, {}), "EmbeddedFiles": []}}


# ---------------------------------------------------------------------------------------------------- quest phase


class QNode:
    def __init__(self, nid: int, typ: str, ins=("In",), outs=("Out",), **fields):
        self.sockets = {"CutDestination": H({"$type": "questSocketDefinition", "connections": [],
                                             "name": cname("CutDestination"), "type": "CutDestination"})}
        for n in ins:
            self.sockets[n] = H({"$type": "questSocketDefinition", "connections": [], "name": cname(n),
                                 "type": "Input"})
        for n in outs:
            self.sockets[n] = H({"$type": "questSocketDefinition", "connections": [], "name": cname(n),
                                 "type": "Output"})
        self.h = H(dict({"$type": typ, "id": nid}, **fields, sockets=list(self.sockets.values())))


def qconnect(a: QNode, out: str, b: QNode, inp: str) -> None:
    c = H({"$type": "graphGraphConnectionDefinition", "destination": b.sockets[inp], "source": a.sockets[out]})
    a.sockets[out].data["connections"].append(c)
    b.sockets[inp].data["connections"].append(c)


def set_fact(nid: int, name: str, value: int, exact: bool = True) -> QNode:
    """Sets a fact to `value`, or adds `value` to it when not `exact`."""
    return QNode(nid, "questFactsDBManagerNodeDefinition",
                 type=H({"$type": "questSetVar_NodeType", "factName": name, "setExactValue": 1 if exact else 0,
                         "value": value}))


def cut(nid: int) -> QNode:
    """Cut control: when reached, stops the node connected to its CutSource, then goes on through Out."""
    return QNode(nid, "questCutControlNodeDefinition", outs=("Out", "CutSource"), permanent=0)


def build_phase() -> dict:
    n_in = QNode(1, "questInputNodeDefinition", ins=(), socketName=cname("In1"))
    n_wait = QNode(2, "questPauseConditionNodeDefinition", condition=H({
        "$type": "questFactsDBCondition",
        "type": H({"$type": "questVarComparison_ConditionType", "comparisonType": "GreaterOrEqual",
                   "factName": REQUEST_FACT, "value": 1})}))
    n_stage0 = set_fact(3, STAGE_FACT, 0)
    n_started = set_fact(4, STARTED_FACT, 1)
    n_scene = QNode(5, "questSceneNodeDefinition", ins=(ENTRY, "Prefetch"), outs=(EXIT, "Default INT", "Default RET"),
                    sceneFile=respath(SCENE_PATH),
                    sceneLocation={"$type": "scnWorldMarker", "nodeRef": noderef(SCENE_MARKER), "tag": cname("None"),
                                   "type": "NodeRef"})
    n_timer = QNode(6, "questPauseConditionNodeDefinition", condition=H({
        "$type": "questTimeCondition",
        "type": H({"$type": "questRealtimeDelay_ConditionType", "hours": 0, "minutes": 0, "seconds": TIMEOUT_S,
                   "miliseconds": 0})}))
    n_cut_timer = cut(7)      # the scene ended: stop the timer
    n_cut_scene = cut(8)      # the timer ran out: stop the scene (gives the cat back)
    n_timed_out = set_fact(9, STAGE_FACT, TIMEOUT_STAGE, exact=False)
    n_req0 = set_fact(10, REQUEST_FACT, 0)
    n_started0 = set_fact(11, STARTED_FACT, 0)
    # a ping (request = PING): answer on READY_FACT, clear the request, wait again
    n_ping = QNode(12, "questConditionNodeDefinition", outs=("True", "False"), condition=H({
        "$type": "questFactsDBCondition",
        "type": H({"$type": "questVarComparison_ConditionType", "comparisonType": "GreaterOrEqual",
                   "factName": REQUEST_FACT, "value": PING})}))
    n_ready = set_fact(13, READY_FACT, 1)
    n_ping0 = set_fact(14, REQUEST_FACT, 0)
    qconnect(n_in, "Out", n_wait, "In")
    qconnect(n_wait, "Out", n_ping, "In")
    qconnect(n_ping, "True", n_ready, "In")
    qconnect(n_ready, "Out", n_ping0, "In")
    qconnect(n_ping0, "Out", n_wait, "In")             # loop
    qconnect(n_ping, "False", n_stage0, "In")
    qconnect(n_stage0, "Out", n_started, "In")
    qconnect(n_started, "Out", n_scene, ENTRY)
    qconnect(n_started, "Out", n_timer, "In")
    for out in (EXIT, "Default INT", "Default RET"):
        qconnect(n_scene, out, n_cut_timer, "In")
    qconnect(n_cut_timer, "CutSource", n_timer, "CutDestination")
    qconnect(n_cut_timer, "Out", n_req0, "In")
    qconnect(n_timer, "Out", n_cut_scene, "In")
    qconnect(n_cut_scene, "CutSource", n_scene, "CutDestination")
    qconnect(n_cut_scene, "Out", n_timed_out, "In")
    qconnect(n_timed_out, "Out", n_req0, "In")
    qconnect(n_req0, "Out", n_started0, "In")
    qconnect(n_started0, "Out", n_wait, "In")          # loop
    nodes = [n.h for n in (n_in, n_wait, n_ping, n_ready, n_ping0, n_stage0, n_started, n_scene, n_timer,
                           n_cut_timer, n_cut_scene, n_timed_out, n_req0, n_started0)]
    return document({"$type": "questQuestPhaseResource", "cookingPlatform": "PLATFORM_PC",
                     "graph": H({"$type": "questGraphDefinition", "nodes": nodes}),
                     "inplacePhases": [], "phasePrefabs": []})


# ---------------------------------------------------------------------------------------------------- scene


def anim_name(name: str) -> H:
    return H({"$type": "scnAnimName", "type": "direct", "unk1": [cname(name)], "unk2": []})


def entity_marker() -> dict:
    """The cat entity (its position and facing when the event starts)."""
    return {"$type": "scnMarker", "type": "Entity", "isMounted": 0,
            "entityRef": {"$type": "gameEntityReference", "type": "EntityRef", "reference": noderef(CAT_COMMUNITY),
                          "names": [cname(CAT_ENTRY)]}}


def mounted_marker() -> dict:
    """Global marker without a node, mounted: the actor plays where it is (the game's setup for an animal that is
    petted in place)."""
    empty = {"$type": "NodeRef", "$storage": "uint64", "$value": "0"}
    return {"$type": "scnMarker", "type": "Global", "isMounted": 1, "nodeRef": empty,
            "entityRef": {"$type": "gameEntityReference", "type": "EntityRef", "reference": dict(empty),
                          "names": []}}


def transform(x: float, y: float, z: float, deg: float) -> dict:
    """Offset in the marker's frame: position, and a turn about the up axis (counter-clockwise from above)."""
    half = math.radians(deg) / 2
    return {"$type": "Transform",
            "position": {"$type": "Vector4", "X": x, "Y": y, "Z": z, "W": 0},
            "orientation": {"$type": "Quaternion", "i": 0, "j": 0, "k": round(math.sin(half), 6) + 0.0,
                            "r": round(math.cos(half), 6) + 0.0}}


def root_motion(player: bool, v: int) -> dict:
    """The cat: root motion off, mounted marker, so it plays where it lies and is never moved (build 4 moved it 0.5
    m with root motion on). V: root motion on, Blend, origin = the cat, moved and turned for version v: V glides
    onto the clip's start and ends on its petting spot."""
    if player:
        ox, oy, oz = version_origin(v)
        return {"$type": "scnPlaySkAnimRootMotionData", "enabled": 1, "placementMode": "Blend",
                "customBlendInTime": -1, "customBlendInCurve": "SinusoidalEaseInOut", "removePitchRollRotation": 1,
                "meshDissolvingEnabled": 1, "originMarker": entity_marker(),
                "originOffset": transform(ox, oy, oz, direction_turn(version_parts(v)[0]))}
    return {"$type": "scnPlaySkAnimRootMotionData", "enabled": 0, "placementMode": "Blend", "customBlendInTime": -1,
            "customBlendInCurve": "SinusoidalEaseInOut", "removePitchRollRotation": 1, "meshDissolvingEnabled": 1,
            "originMarker": mounted_marker(), "originOffset": transform(0, 0, 0, 0)}


def euler(angles: tuple) -> dict:
    pitch, yaw, roll = angles
    return {"$type": "EulerAngles", "Pitch": pitch, "Roll": roll, "Yaw": yaw}


def camera_params() -> list[dict]:
    """Per-gender first-person camera transition of V's event (see CAMERA_IN, CAMERA_OUT)."""
    blend_in = camera_samples(CAMERA_IN, BLEND_IN_SAMPLES)
    end = camera_samples(CAMERA_OUT, END_SAMPLES)
    weights = [round(i / (BLEND_IN_SAMPLES - 1), 4) for i in range(BLEND_IN_SAMPLES)]
    return [{"$type": "scnfppGenderSpecificParams", "genderMask": {"$type": "scnGenderMask", "mask": mask},
             "idleCameraLs": euler((0, 0, 0)), "idleControlCameraMs": euler((0, 0, 0)),
             "transitionBlendInCameraSpace": list(weights),
             "transitionBlendInTrajectorySpaceAngles": [euler(a) for a in blend_in],
             "transitionEndInputAngles": [euler(a) for a in end]} for mask in GENDER_MASKS]


def anim_event(eid: int, actor: int, clip: str, player: bool, v: int) -> H:
    blend_in, blend_out = (V_BLEND_IN, V_BLEND_OUT) if player else (CAT_BLEND_IN, CAT_BLEND_OUT)
    ev = {
        "$type": "scnPlaySkAnimEvent",
        "id": {"$type": "scnSceneEventId", "id": str(eid)},
        "type": "0",
        "startTime": 0,
        "duration": CLIP_MS,
        "performer": {"$type": "scnPerformerId", "id": performer(actor)},
        "actorComponent": cname("body"),
        "animName": anim_name(clip),
        "gameplayAnimName": anim_name("None"),
        "animData": {"$type": "scneventsPlayAnimEventExData", "weight": 1, "bodyPartMask": cname("None"),
                     "basic": {"$type": "scneventsPlayAnimEventData", "blendIn": blend_in, "blendOut": blend_out,
                               "blendInCurve": "SinusoidalEaseInOut", "blendOutCurve": "SinusoidalEaseInOut",
                               "clipFront": 0, "clipEnd": 0, "stretch": 1}},
        "neckWeight": 1,
        "genderSpecificParams": camera_params() if player else [],
        "FPPControlActive": 1 if player else 0,
        "blendOverride": "CopyPitch_CopyYaw",
        "cameraBlendInDuration": CAMERA_BLEND,
        "cameraBlendOutDuration": CAMERA_BLEND,
        "cameraParallaxSpace": "Camera" if player else "Trajectory",
        "cameraUseTrajectorySpace": 1,
        "rootMotionData": root_motion(player, v),
        # Z snapping off: V's height comes from the cat's root plus the version's offset (the fifth build snapped V
        # onto the basket's rim). The game's own lying and bed scenes do the same with a Z offset.
        "playerData": {"$type": "scnPlayerAnimData", "unmountBodyCarry": 1, "useZSnapping": 0,
                       "tierData": H({"$type": "gameSceneTier4Data", "emptyHands": 1,
                                      "tier": "Tier4_FPPCinematic"}) if player else None},
    }
    return H(ev)


def scn_out(stamp: int, dest: int, in_ordinal: int = 0, out_ordinal: int = 0) -> dict:
    """Output socket (stamp name, ordinal) -> input of node `dest`. Section and end nodes have one input (ordinal 0);
    a quest node inside a scene lists its inputs in isockMappings (CutDestination, In), so its "In" is ordinal 1,
    and its outputs are stamp name 0 with the ordinal of osockMappings (a condition: 0 True, 1 False)."""
    return {"$type": "scnOutputSocket",
            "stamp": {"$type": "scnOutputSocketStamp", "name": stamp, "ordinal": out_ordinal},
            "destinations": [{"$type": "scnInputSocketId", "nodeId": {"$type": "scnNodeId", "id": dest},
                              "isockStamp": {"$type": "scnInputSocketStamp", "name": 0, "ordinal": in_ordinal}}]}


def scene_stage(nid: int, stage: int, dest: int, in_ordinal: int = 0) -> H:
    """A quest node inside the scene that sets the stage fact (for the debug log), then goes on to `dest`."""
    q = set_fact(nid, STAGE_FACT, stage)
    return H({"$type": "scnQuestNode", "nodeId": {"$type": "scnNodeId", "id": nid}, "ffStrategy": "automatic",
              "questNode": q.h, "isockMappings": [cname("CutDestination"), cname("In")],
              "osockMappings": [cname("Out")], "outputSockets": [scn_out(0, dest, in_ordinal)]})


CHECK_BASE, SECTION_BASE = 100, 200


def in_ordinal(dest: int) -> int:
    """Input ordinal of a scene node: a check (quest node) has "In" at 1, a section 0."""
    return 1 if CHECK_BASE <= dest < SECTION_BASE else 0


def scene_version_check(nid: int, value: int, if_true: int, if_false: int) -> H:
    """A quest condition inside the scene: fact VERSION_FACT >= value goes to `if_true`, else to `if_false` (each a
    check or a section)."""
    q = QNode(nid, "questConditionNodeDefinition", outs=("True", "False"), condition=H({
        "$type": "questFactsDBCondition",
        "type": H({"$type": "questVarComparison_ConditionType", "comparisonType": "GreaterOrEqual",
                   "factName": VERSION_FACT, "value": value})}))
    return H({"$type": "scnQuestNode", "nodeId": {"$type": "scnNodeId", "id": nid}, "ffStrategy": "automatic",
              "questNode": q.h, "isockMappings": [cname("CutDestination"), cname("In")],
              "osockMappings": [cname("True"), cname("False")],
              "outputSockets": [scn_out(0, if_true, in_ordinal(if_true), 0),
                                scn_out(0, if_false, in_ordinal(if_false), 1)]})


def version_tree(lo: int, hi: int, checks: list) -> int:
    """Binary search over the versions lo..hi: returns the id of the subtree's first node (a check, or the section
    itself) and appends the checks it needs. Ids are handed out in pre-order from CHECK_BASE."""
    if lo == hi:
        return section_id(lo)
    mid = (lo + hi + 1) // 2
    nid = CHECK_BASE + len(checks)
    checks.append(None)                      # reserve the id, fill in after the children
    if_true = version_tree(mid, hi, checks)
    if_false = version_tree(lo, mid - 1, checks)
    checks[nid - CHECK_BASE] = scene_version_check(nid, mid, if_true, if_false)
    assert nid < SECTION_BASE
    return nid


def section_id(v: int) -> int:
    return SECTION_BASE + v


def section(v: int, finished: int) -> H:
    return H({"$type": "scnSectionNode", "nodeId": {"$type": "scnNodeId", "id": section_id(v)},
              "ffStrategy": "automatic", "sectionDuration": {"$type": "scnSceneTime", "stu": SECTION_MS},
              "actorBehaviors": [{"$type": "scnSectionInternalsActorBehavior",
                                  "actorId": {"$type": "scnActorId", "id": a}, "behaviorMode": "OnlyIfAlive"}
                                 for a in (CAT_ACTOR, PLAYER_ACTOR)],
              "events": [anim_event(event_id(2 * v + 1), CAT_ACTOR, CAT_CLIP, False, v),
                         anim_event(event_id(2 * v + 2), PLAYER_ACTOR, PLAYER_CLIP, True, v)],
              # stamp 1: the section's second output (unused here, present on every game section)
              "outputSockets": [scn_out(0, finished, 1),
                                {"$type": "scnOutputSocket", "destinations": [],
                                 "stamp": {"$type": "scnOutputSocketStamp", "name": 1, "ordinal": 0}}]})


def actor_common(actor_id: int, sets: list[int]) -> dict:
    return {"actorId": {"$type": "scnActorId", "id": actor_id},
            "bodyCinematicAnimSets": [{"$type": "scnCinematicAnimSetSRRefId", "id": i} for i in sets],
            "lipsyncAnimSet": {"$type": "scnLipsyncAnimSetSRRefId", "id": NONE_ID},
            "specAppearance": cname("default")}


def build_scene() -> dict:
    start, end, entered, finished = 1, 3, 4, 5
    checks: list = []
    first = version_tree(0, VERSIONS - 1, checks)
    nodes = [
        H({"$type": "scnStartNode", "nodeId": {"$type": "scnNodeId", "id": start}, "ffStrategy": "automatic",
           "outputSockets": [scn_out(0, entered, 1)]}),
        scene_stage(entered, 1, first, in_ordinal(first)),
    ]
    nodes += checks
    nodes += [section(v, finished) for v in range(VERSIONS)]
    nodes += [
        scene_stage(finished, 2, end),
        H({"$type": "scnEndNode", "nodeId": {"$type": "scnNodeId", "id": end}, "ffStrategy": "automatic",
           "type": "Terminating", "outputSockets": []}),
    ]
    cat = dict({"$type": "scnActorDef", "acquisitionPlan": "community", "actorName": "Nibbles",
                "communityParams": {"$type": "scnCommunityParams", "entryName": cname(CAT_ENTRY),
                                    "reference": noderef(CAT_COMMUNITY), "forceMaxVisibility": 0}},
               **actor_common(CAT_ACTOR, CAT_SETS))
    player = dict({"$type": "scnPlayerActorDef", "acquisitionPlan": "findInContext", "playerName": "Player",
                   "findActorInContextParams": {"$type": "scnFindEntityInContextParams",
                                                "contextualName": "Player",
                                                "specRecordId": tdbid("Character.Player_Puppet_Base")},
                   "specCharacterRecordId": tdbid("Character.Player_Puppet_Base")},
                  **actor_common(PLAYER_ACTOR, PLAYER_SETS))
    refs = {"$type": "scnSRRefCollection",
            "cinematicAnimSets": [{"$type": "scnCinematicAnimSetSRRef", "asyncAnimSet": respath(p),
                                   "isOverride": o, "priority": pr} for p, o, pr, _ in ANIM_SETS],
            "cinematicAnimNames": [{"$type": "scnAnimSetAnimNames", "animationNames": [cname(n) for n in names]}
                                   for _, _, _, names in ANIM_SETS]}
    root = {
        "$type": "scnSceneResource",
        "cookingPlatform": "PLATFORM_PC",
        "version": 5,
        "sceneCategoryTag": "otherOpenWorld",
        "actors": [cat],
        "playerActors": [player],
        "resouresReferences": refs,
        "entryPoints": [{"$type": "scnEntryPoint", "name": cname(ENTRY), "nodeId": {"$type": "scnNodeId", "id": start}}],
        "exitPoints": [{"$type": "scnExitPoint", "name": cname(EXIT), "nodeId": {"$type": "scnNodeId", "id": end}}],
        "sceneGraph": H({"$type": "scnSceneGraph", "graph": nodes,
                         "startNodes": [{"$type": "scnNodeId", "id": start}],
                         "endNodes": [{"$type": "scnNodeId", "id": end}]}),
    }
    return document(root)


# ---------------------------------------------------------------------------------------------------- build / check


def write(work: str, rel: str, doc: dict) -> str:
    path = os.path.join(work, "json", rel + ".json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, indent=1)
    return path


def strip_handles(obj):
    """Drops handle numbering, so two JSON trees compare by content."""
    if isinstance(obj, dict):
        return {k: strip_handles(v) for k, v in obj.items() if k not in ("HandleId", "HandleRefId")}
    if isinstance(obj, list):
        return [strip_handles(v) for v in obj]
    return obj


def subset(a, b, path="") -> list[str]:
    """Paths where the generated value `a` is not what WolvenKit wrote back in `b` (extra defaults in b are fine)."""
    if isinstance(a, dict):
        if not isinstance(b, dict):
            return [path]
        out = []
        for k, v in a.items():
            if k not in b:
                out.append(f"{path}/{k} (dropped)")
            else:
                out += subset(v, b[k], f"{path}/{k}")
        return out
    if isinstance(a, list):
        if not isinstance(b, list) or len(a) != len(b):
            return [f"{path} (list)"]
        out = []
        for i, (x, y) in enumerate(zip(a, b)):
            out += subset(x, y, f"{path}[{i}]")
        return out
    if isinstance(a, float) or isinstance(b, float):
        return [] if abs(float(a) - float(b)) < 1e-5 else [f"{path}: {a} != {b}"]
    return [] if a == b or str(a) == str(b) else [f"{path}: {a} != {b}"]


def check(generated: str, reserialized: str) -> int:
    bad = 0
    for rel in (PHASE_PATH, SCENE_PATH):
        name = os.path.basename(rel) + ".json"
        with open(os.path.join(generated, "json", rel + ".json"), encoding="utf-8") as f:
            a = strip_handles(json.load(f)["Data"]["RootChunk"])
        with open(os.path.join(reserialized, name), encoding="utf-8") as f:
            b = strip_handles(json.load(f)["Data"]["RootChunk"])
        diff = subset(a, b)
        for d in diff[:20]:
            print(f"{name}: {d}")
        bad += len(diff)
        print(f"{name}: {'OK' if not diff else str(len(diff)) + ' differences'}")
    return 1 if bad else 0


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[0] == "--build":
        for rel, doc in ((PHASE_PATH, build_phase()), (SCENE_PATH, build_scene())):
            print(write(argv[1], rel, doc))
        return 0
    if len(argv) == 3 and argv[0] == "--check":
        return check(argv[1], argv[2])
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
