/*
    KMR AI Medic Revive by Komaros Rex 
    
    exec it in init.sqf [] execVM "addons\kmr_ai_medic_revive.sqf";

    Uses the vanilla Arma 3 Revive state. It does not handle damage and does
    not create a custom incapacitated state. Only AI units with the Medic
    trait can revive an incapacitated player from their own group.

    script designed and customized for StrefaGier.com.pl & 317th Scythers

*/

if (missionNamespace getVariable ["SG317_AMR_started", false]) exitWith {};
missionNamespace setVariable ["SG317_AMR_started", true];

SG317_AMR_REVIVE_DISTANCE = 2.5;
SG317_AMR_REVIVE_TIME = 6;
SG317_AMR_RESCUE_TIMEOUT = 90;
SG317_AMR_MOVE_ORDER_INTERVAL = 2;
SG317_AMR_CORPSE_TIMEOUT = 180;

SG317_fnc_aiMedicNotifyPatient = {
    params ["_medic"];
    if (!hasInterface || {isNull _medic}) exitWith {};

    private _message = format [
        "Medic %1 is going to revive you Commander",
        name _medic
    ];

    hint _message;
    systemChat _message;
};

SG317_fnc_aiMedicNotifyAIRevive = {
    params ["_medic", "_casualtyName"];
    if (!hasInterface || {isNull _medic}) exitWith {};

    systemChat format [
        "Medic %1 is going to revive %2",
        name _medic,
        _casualtyName
    ];
};

SG317_fnc_aiMedicReleaseServer = {
    params ["_medic", "_patient"];
    if (!isServer) exitWith {};

    if (!isNull _patient && {(_patient getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic}) then {
        _patient setVariable ["SG317_AMR_assignedMedic", objNull, true];
        _patient setVariable ["SG317_AMR_assignedAt", -1, true];
    };

    if (!isNull _medic && {(_medic getVariable ["SG317_AMR_patient", objNull]) isEqualTo _patient}) then {
        _medic setVariable ["SG317_AMR_busy", false, true];
        _medic setVariable ["SG317_AMR_patient", objNull, true];
    };
};

SG317_fnc_aiMedicFinishServer = {
    params ["_medic", "_patient"];
    if (!isServer) exitWith {};
    if (isNull _medic || {isNull _patient}) exitWith {};
    if (!alive _medic || {!alive _patient}) exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };
    if (!isPlayer _patient) exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };
    if (!((_patient getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic)) exitWith {};
    if (!((_medic getVariable ["SG317_AMR_patient", objNull]) isEqualTo _patient)) exitWith {};
    if ((group _medic) != (group _patient)) exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };
    if (!(_medic getUnitTrait "Medic")) exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };
    if ((lifeState _patient) != "INCAPACITATED") exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };
    if ((lifeState _medic) == "INCAPACITATED" || {(_medic distance _patient) > (SG317_AMR_REVIVE_DISTANCE + 1)}) exitWith {
        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
    };

    // End the vanilla Revive state on the machine that owns the player.
    [_patient, false] remoteExecCall ["setUnconscious", _patient];
    ["#rev", 1, _patient] remoteExecCall ["BIS_fnc_reviveOnState", _patient];

    [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
};

SG317_fnc_aiMedicTaskLocal = {
    params ["_medic", "_patient"];
    if (isNull _medic || {isNull _patient}) exitWith {};
    if (!local _medic) exitWith {};

    private _oldBehaviour = behaviour _medic;
    private _oldUnitPos = unitPos _medic;
    private _deadline = time + SG317_AMR_RESCUE_TIMEOUT;
    private _nextMoveOrder = 0;
    private _reached = false;

    _medic enableAI "ANIM";
    _medic enableAI "MOVE";
    _medic enableAI "PATH";
    _medic setUnitPos "AUTO";
    _medic setBehaviourStrong "AWARE";
    _medic forceSpeed -1;

    while {
        alive _medic &&
        {alive _patient} &&
        {(lifeState _patient) == "INCAPACITATED"} &&
        {(lifeState _medic) != "INCAPACITATED"} &&
        {(group _medic) == (group _patient)} &&
        {(_patient getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic} &&
        {time < _deadline}
    } do {
        if ((_medic distance _patient) <= SG317_AMR_REVIVE_DISTANCE) exitWith {
            _reached = true;
        };

        if (time >= _nextMoveOrder) then {
            _nextMoveOrder = time + SG317_AMR_MOVE_ORDER_INTERVAL;
            _medic doMove (getPosATL _patient);
        };
        sleep 0.25;
    };

    if (_reached) then {
        doStop _medic;
        _medic setUnitPos "MIDDLE";
        _medic doWatch _patient;
        _medic playActionNow "MedicOther";

        private _reviveEnd = time + SG317_AMR_REVIVE_TIME;
        while {
            alive _medic &&
            {alive _patient} &&
            {(lifeState _patient) == "INCAPACITATED"} &&
            {(lifeState _medic) != "INCAPACITATED"} &&
            {(_medic distance _patient) <= (SG317_AMR_REVIVE_DISTANCE + 1)} &&
            {(_patient getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic} &&
            {time < _reviveEnd}
        } do {
            _medic doWatch _patient;
            sleep 0.25;
        };

        if (
            alive _medic &&
            {alive _patient} &&
            {(lifeState _patient) == "INCAPACITATED"} &&
            {(lifeState _medic) != "INCAPACITATED"} &&
            {(_medic distance _patient) <= (SG317_AMR_REVIVE_DISTANCE + 1)}
        ) then {
            [_medic, _patient] remoteExecCall ["SG317_fnc_aiMedicFinishServer", 2];
        } else {
            [_medic, _patient] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
        };
    } else {
        [_medic, _patient] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
    };

    if (alive _medic && {(lifeState _medic) != "INCAPACITATED"}) then {
        _medic enableAI "ANIM";
        _medic enableAI "MOVE";
        _medic enableAI "PATH";
        _medic setUnitPos _oldUnitPos;
        _medic setBehaviourStrong _oldBehaviour;
        _medic forceSpeed -1;
        _medic doWatch objNull;

        private _leader = leader (group _medic);
        if (!isNull _leader && {!(_leader isEqualTo _medic)}) then {
            _medic doFollow _leader;
        };
    };
};

SG317_fnc_registerDeadAIServer = {
    params ["_corpse", "_group", "_savedData"];
    if (!isServer) exitWith {};
    if (isNull _corpse || {isNull _group}) exitWith {};
    if (((units _group) findIf {isPlayer _x}) < 0) exitWith {};
    if (_corpse getVariable ["SG317_AMR_corpseRegistered", false]) exitWith {};

    _corpse setVariable ["SG317_AMR_corpseRegistered", true, true];
    _corpse setVariable ["SG317_AMR_originalGroup", _group, true];
    _corpse setVariable ["SG317_AMR_savedData", _savedData, false];
    _corpse setVariable ["SG317_AMR_deathTime", time, true];
    _corpse setVariable ["SG317_AMR_assignedMedic", objNull, true];
    _corpse setVariable ["SG317_AMR_assignedAt", -1, true];

    private _corpses = missionNamespace getVariable ["SG317_AMR_corpses", []];
    _corpses pushBackUnique _corpse;
    missionNamespace setVariable ["SG317_AMR_corpses", _corpses];
};

SG317_fnc_restoreDeadAILocal = {
    params ["_corpse", "_medic", "_group", "_savedData"];
    if (isNull _corpse || {isNull _medic} || {isNull _group}) exitWith {
        [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
    };
    if (!local _group) exitWith {
        [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
    };

    _savedData params [
        "_className",
        "_loadout",
        "_rank",
        "_skill",
        "_face",
        "_speaker",
        "_unitName",
        "_direction"
    ];

    private _spawnPos = getPosATL _corpse;
    private _newUnit = _group createUnit [_className, _spawnPos, [], 0, "CAN_COLLIDE"];

    if (isNull _newUnit) exitWith {
        [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
    };

    _newUnit setDir _direction;
    _newUnit setUnitLoadout _loadout;
    _newUnit setRank _rank;
    _newUnit setSkill _skill;
    _newUnit setFace _face;
    _newUnit setSpeaker _speaker;
    _newUnit setName _unitName;
    _newUnit setDamage 0;
    _newUnit setUnitPos "AUTO";
    _newUnit enableAI "ALL";
    [_newUnit] joinSilent _group;

    private _leader = leader _group;
    if (!isNull _leader && {!(_leader isEqualTo _newUnit)}) then {
        _newUnit doFollow _leader;
    };

    [_corpse, _medic, _newUnit] remoteExecCall ["SG317_fnc_confirmDeadAIRestoreServer", 2];
};

SG317_fnc_confirmDeadAIRestoreServer = {
    params ["_corpse", "_medic", "_newUnit"];
    if (!isServer) exitWith {};

    private _originalGroup = if (isNull _corpse) then {grpNull} else {
        _corpse getVariable ["SG317_AMR_originalGroup", grpNull]
    };

    if (isNull _newUnit || {!alive _newUnit} || {isNull _originalGroup} || {(group _newUnit) != _originalGroup}) exitWith {
        [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
    };

    if (!isNull _corpse) then {
        { deleteVehicle _x; } forEach (getCorpseWeaponholders _corpse);
        deleteVehicle _corpse;
    };

    [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
};

SG317_fnc_aiMedicRestoreCorpseServer = {
    params ["_medic", "_corpse"];
    if (!isServer) exitWith {};
    if (isNull _medic || {isNull _corpse}) exitWith {};

    private _group = _corpse getVariable ["SG317_AMR_originalGroup", grpNull];
    if (
        isNull _group ||
        {!alive _medic} ||
        {!(_medic getUnitTrait "Medic")} ||
        {(lifeState _medic) == "INCAPACITATED"} ||
        {(group _medic) != _group} ||
        {(_medic distance _corpse) > (SG317_AMR_REVIVE_DISTANCE + 1)} ||
        {!((_corpse getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic)}
    ) exitWith {
        [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
    };

    private _savedData = _corpse getVariable ["SG317_AMR_savedData", []];
    if ((count _savedData) < 8) exitWith {
        [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
    };

    private _groupLeader = leader _group;
    if (isNull _groupLeader) exitWith {
        [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
    };

    [_corpse, _medic, _group, _savedData] remoteExecCall ["SG317_fnc_restoreDeadAILocal", _groupLeader];
};

SG317_fnc_aiMedicCorpseTaskLocal = {
    params ["_medic", "_corpse"];
    if (isNull _medic || {isNull _corpse} || {!local _medic}) exitWith {};

    private _oldBehaviour = behaviour _medic;
    private _oldUnitPos = unitPos _medic;
    private _deadline = time + SG317_AMR_RESCUE_TIMEOUT;
    private _nextMoveOrder = 0;
    private _reached = false;

    _medic enableAI "ANIM";
    _medic enableAI "MOVE";
    _medic enableAI "PATH";
    _medic setUnitPos "AUTO";
    _medic setBehaviourStrong "AWARE";
    _medic forceSpeed -1;

    while {
        alive _medic &&
        {!isNull _corpse} &&
        {(lifeState _medic) != "INCAPACITATED"} &&
        {(_corpse getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic} &&
        {time < _deadline}
    } do {
        if ((_medic distance _corpse) <= SG317_AMR_REVIVE_DISTANCE) exitWith {
            _reached = true;
        };

        if (time >= _nextMoveOrder) then {
            _nextMoveOrder = time + SG317_AMR_MOVE_ORDER_INTERVAL;
            _medic doMove (getPosATL _corpse);
        };
        sleep 0.25;
    };

    if (_reached) then {
        doStop _medic;
        _medic setUnitPos "MIDDLE";
        _medic doWatch _corpse;
        _medic playActionNow "MedicOther";

        private _reviveEnd = time + SG317_AMR_REVIVE_TIME;
        waitUntil {
            sleep 0.25;
            !alive _medic ||
            {isNull _corpse} ||
            {(lifeState _medic) == "INCAPACITATED"} ||
            {(_medic distance _corpse) > (SG317_AMR_REVIVE_DISTANCE + 1)} ||
            {!((_corpse getVariable ["SG317_AMR_assignedMedic", objNull]) isEqualTo _medic)} ||
            {time >= _reviveEnd}
        };

        if (
            alive _medic &&
            {!isNull _corpse} &&
            {(lifeState _medic) != "INCAPACITATED"} &&
            {(_medic distance _corpse) <= (SG317_AMR_REVIVE_DISTANCE + 1)}
        ) then {
            [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicRestoreCorpseServer", 2];
        } else {
            [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
        };
    } else {
        [_medic, _corpse] remoteExecCall ["SG317_fnc_aiMedicReleaseServer", 2];
    };

    if (alive _medic && {(lifeState _medic) != "INCAPACITATED"}) then {
        _medic enableAI "ANIM";
        _medic enableAI "MOVE";
        _medic enableAI "PATH";
        _medic setUnitPos _oldUnitPos;
        _medic setBehaviourStrong _oldBehaviour;
        _medic forceSpeed -1;
        _medic doWatch objNull;

        private _leader = leader (group _medic);
        if (!isNull _leader && {!(_leader isEqualTo _medic)}) then {
            _medic doFollow _leader;
        };
    };
};

// Register a local Killed handler on every AI that belongs to a player's group.
// The handler follows unit locality, so this loop also works with player-owned AI
// and Headless Clients.
[] spawn {
    while {true} do {
        private _playerGroups = [];
        { _playerGroups pushBackUnique (group _x); } forEach allPlayers;

        {
            {
                if (!isPlayer _x && {alive _x} && {local _x} && {!(_x getVariable ["SG317_AMR_killedHandlerAdded", false])}) then {
                    _x setVariable ["SG317_AMR_killedHandlerAdded", true, false];
                    _x addEventHandler ["Killed", {
                        params ["_unit"];

                        private _savedData = [
                            typeOf _unit,
                            getUnitLoadout _unit,
                            rank _unit,
                            skill _unit,
                            face _unit,
                            speaker _unit,
                            name _unit,
                            getDir _unit
                        ];

                        [_unit, group _unit, _savedData] remoteExecCall ["SG317_fnc_registerDeadAIServer", 2];
                    }];
                };
            } forEach (units _x);
        } forEach _playerGroups;

        sleep 2;
    };
};

if (isServer) then {
    [] spawn {
        while {true} do {
            // Clear assignments that became invalid or whose task timed out.
            {
                private _patient = _x;
                private _medic = _patient getVariable ["SG317_AMR_assignedMedic", objNull];

                if (!isNull _medic) then {
                    private _assignedAt = _patient getVariable ["SG317_AMR_assignedAt", time];
                    if (
                        !alive _patient ||
                        {!alive _medic} ||
                        {(lifeState _patient) != "INCAPACITATED"} ||
                        {(lifeState _medic) == "INCAPACITATED"} ||
                        {(group _medic) != (group _patient)} ||
                        {time > (_assignedAt + SG317_AMR_RESCUE_TIMEOUT + SG317_AMR_REVIVE_TIME + 10)}
                    ) then {
                        [_medic, _patient] call SG317_fnc_aiMedicReleaseServer;
                    };
                };
            } forEach allPlayers;

            // Assign the closest free AI medic from the incapacitated player's group.
            {
                private _patient = _x;
                if (
                    alive _patient &&
                    {(lifeState _patient) == "INCAPACITATED"} &&
                    {isNull (_patient getVariable ["SG317_AMR_assignedMedic", objNull])}
                ) then {
                    // A downed player has priority over an AI corpse.
                    {
                        private _currentPatient = _x getVariable ["SG317_AMR_patient", objNull];
                        if (
                            !isNull _currentPatient &&
                            {_currentPatient getVariable ["SG317_AMR_corpseRegistered", false]}
                        ) then {
                            [_x, _currentPatient] call SG317_fnc_aiMedicReleaseServer;
                        };
                    } forEach (units group _patient);

                    private _availableMedics = (units group _patient) select {
                        !isPlayer _x &&
                        {alive _x} &&
                        {_x getUnitTrait "Medic"} &&
                        {(lifeState _x) != "INCAPACITATED"} &&
                        {!(_x getVariable ["SG317_AMR_busy", false])} &&
                        {isNull objectParent _x}
                    };

                    if ((count _availableMedics) > 0) then {
                        private _sorted = [_availableMedics, [], {_x distance _patient}, "ASCEND"] call BIS_fnc_sortBy;
                        private _medic = _sorted select 0;

                        _medic setVariable ["SG317_AMR_busy", true, true];
                        _medic setVariable ["SG317_AMR_patient", _patient, true];
                        _patient setVariable ["SG317_AMR_assignedMedic", _medic, true];
                        _patient setVariable ["SG317_AMR_assignedAt", time, true];

                        [_medic] remoteExecCall ["SG317_fnc_aiMedicNotifyPatient", _patient];
                        [_medic, _patient] remoteExec ["SG317_fnc_aiMedicTaskLocal", _medic];
                    };
                };
            } forEach allPlayers;

            // Maintain the list of eligible AI corpses and release stale tasks.
            private _corpses = missionNamespace getVariable ["SG317_AMR_corpses", []];
            private _activeCorpses = [];

            {
                private _corpse = _x;
                if (!isNull _corpse) then {
                    private _group = _corpse getVariable ["SG317_AMR_originalGroup", grpNull];
                    private _deathTime = _corpse getVariable ["SG317_AMR_deathTime", time];
                    private _medic = _corpse getVariable ["SG317_AMR_assignedMedic", objNull];
                    private _eligible =
                        !isNull _group &&
                        {((units _group) findIf {isPlayer _x}) >= 0} &&
                        {time <= (_deathTime + SG317_AMR_CORPSE_TIMEOUT)};

                    if (_eligible) then {
                        _activeCorpses pushBack _corpse;

                        if (!isNull _medic) then {
                            private _assignedAt = _corpse getVariable ["SG317_AMR_assignedAt", time];
                            if (
                                !alive _medic ||
                                {(lifeState _medic) == "INCAPACITATED"} ||
                                {(group _medic) != _group} ||
                                {time > (_assignedAt + SG317_AMR_RESCUE_TIMEOUT + SG317_AMR_REVIVE_TIME + 10)}
                            ) then {
                                [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
                            };
                        };
                    } else {
                        if (!isNull _medic) then {
                            [_medic, _corpse] call SG317_fnc_aiMedicReleaseServer;
                        };
                    };
                };
            } forEach _corpses;

            missionNamespace setVariable ["SG317_AMR_corpses", _activeCorpses];

            // Players were assigned first; remaining free medics may restore AI.
            {
                private _corpse = _x;
                private _group = _corpse getVariable ["SG317_AMR_originalGroup", grpNull];

                if (
                    !isNull _group &&
                    {isNull (_corpse getVariable ["SG317_AMR_assignedMedic", objNull])}
                ) then {
                    private _availableMedics = (units _group) select {
                        !isPlayer _x &&
                        {alive _x} &&
                        {_x getUnitTrait "Medic"} &&
                        {(lifeState _x) != "INCAPACITATED"} &&
                        {!(_x getVariable ["SG317_AMR_busy", false])} &&
                        {isNull objectParent _x}
                    };

                    if ((count _availableMedics) > 0) then {
                        private _sorted = [_availableMedics, [], {_x distance _corpse}, "ASCEND"] call BIS_fnc_sortBy;
                        private _medic = _sorted select 0;

                        _medic setVariable ["SG317_AMR_busy", true, true];
                        _medic setVariable ["SG317_AMR_patient", _corpse, true];
                        _corpse setVariable ["SG317_AMR_assignedMedic", _medic, true];
                        _corpse setVariable ["SG317_AMR_assignedAt", time, true];

                        private _savedData = _corpse getVariable ["SG317_AMR_savedData", []];
                        private _casualtyName = if ((count _savedData) >= 7) then {_savedData select 6} else {"AI soldier"};
                        {
                            [_medic, _casualtyName] remoteExecCall ["SG317_fnc_aiMedicNotifyAIRevive", _x];
                        } forEach ((units _group) select {isPlayer _x});

                        [_medic, _corpse] remoteExec ["SG317_fnc_aiMedicCorpseTaskLocal", _medic];
                    };
                };
            } forEach _activeCorpses;

            sleep 1;
        };
    };
};
