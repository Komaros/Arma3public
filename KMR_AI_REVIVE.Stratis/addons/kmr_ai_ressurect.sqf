/*
    KMR_AI_RESSURECT Player as Medic has Corpse Resurrection Action
    by Komaros Rex 
    
    A player with the Medic trait can use a hold action on an AI corpse.
    script designed and customized for StrefaGier.com.pl & 317th Scythers
    exec it in init.sqf [] execVM "addons\kmr_ai_ressurect.sqf";
*/

if (missionNamespace getVariable ["SG317_RES_started", false]) exitWith {};
missionNamespace setVariable ["SG317_RES_started", true];

SG317_RES_DISTANCE = 2;
SG317_RES_ACTION_TIME = 6;
SG317_RES_MAXSUBBS = 8;

SG317_fnc_resurrectGroupHasRoom = {
    params ["_group"];
    if (isNull _group) exitWith {false};

    private _aliveBots = (units _group) select {
        !isPlayer _x && {alive _x}
    };

    (count _aliveBots) < SG317_RES_MAXSUBBS
};

SG317_fnc_resurrectReleaseServer = {
    params ["_corpse", "_caller"];
    if (!isServer || {isNull _corpse}) exitWith {};

    if ((_corpse getVariable ["SG317_RES_reservedBy", objNull]) isEqualTo _caller) then {
        _corpse setVariable ["SG317_RES_reservedBy", objNull, true];
        _corpse setVariable ["SG317_RES_reservedAt", -1, true];
    };
};

SG317_fnc_resurrectCreateLocal = {
    params ["_corpse", "_caller", "_className", "_spawnPos", "_direction"];
    if (!hasInterface || {!local _caller}) exitWith {};

    if (
        isNull _corpse ||
        {!alive _caller} ||
        {!(_caller getUnitTrait "Medic")} ||
        {(_caller distance _corpse) > (SG317_RES_DISTANCE + 0.5)}
    ) exitWith {
        [_corpse, _caller] remoteExecCall ["SG317_fnc_resurrectReleaseServer", 2];
    };

    private _group = group _caller;
    if (isNull _group) exitWith {
        [_corpse, _caller] remoteExecCall ["SG317_fnc_resurrectReleaseServer", 2];
    };

    private _newUnit = _group createUnit [_className, _spawnPos, [], 0, "CAN_COLLIDE"];
    if (isNull _newUnit) exitWith {
        [_corpse, _caller] remoteExecCall ["SG317_fnc_resurrectReleaseServer", 2];
    };

    // Joining once more normalises the side when an enemy class is resurrected
    // into the player's group.
    [_newUnit] joinSilent _group;
    _newUnit setDir _direction;
    _newUnit setDamage 0;
    _newUnit setUnitPos "AUTO";
    _newUnit enableAI "ALL";

    private _leader = leader _group;
    if (!isNull _leader && {!(_leader isEqualTo _newUnit)}) then {
        _newUnit doFollow _leader;
    };

    // Final safety limit. Remove the newly resurrected unit first. If the
    // group is still over the limit, remove random excess AI subordinates.
    private _groupBots = (units _group) select {
        !isPlayer _x && {alive _x}
    };

    if ((count _groupBots) > SG317_RES_MAXSUBBS) then {
        systemChat "You can control max 8 units!";

        private _excessCount = (count _groupBots) - SG317_RES_MAXSUBBS;
        private _botsToRemove = [];

        if (_newUnit in _groupBots) then {
            _botsToRemove pushBack _newUnit;
            _groupBots deleteAt (_groupBots find _newUnit);
        };

        while {(count _botsToRemove) < _excessCount && {(count _groupBots) > 0}} do {
            private _randomIndex = floor random (count _groupBots);
            _botsToRemove pushBack (_groupBots deleteAt _randomIndex);
        };

        { deleteVehicle _x; } forEach _botsToRemove;
    };

    if (isNull _newUnit || {!alive _newUnit}) exitWith {
        [_corpse, _caller] remoteExecCall ["SG317_fnc_resurrectReleaseServer", 2];
    };

    [_corpse, _caller, _newUnit] remoteExecCall ["SG317_fnc_resurrectConfirmServer", 2];
};

SG317_fnc_resurrectConfirmServer = {
    params ["_corpse", "_caller", "_newUnit"];
    if (!isServer) exitWith {};

    if (
        isNull _corpse ||
        {isNull _caller} ||
        {isNull _newUnit} ||
        {!alive _newUnit} ||
        {!((_corpse getVariable ["SG317_RES_reservedBy", objNull]) isEqualTo _caller)} ||
        {(group _newUnit) != (group _caller)}
    ) exitWith {
        if (!isNull _newUnit) then { deleteVehicle _newUnit; };
        [_corpse, _caller] call SG317_fnc_resurrectReleaseServer;
    };

    { deleteVehicle _x; } forEach (getCorpseWeaponholders _corpse);
    deleteVehicle _corpse;
};

SG317_fnc_resurrectReserveServer = {
    params ["_corpse", "_caller"];
    if (!isServer) exitWith {};
    if (isNull _corpse || {isNull _caller}) exitWith {};
    if (alive _corpse || {!alive _caller}) exitWith {};
    if (isPlayer _corpse || {(getPlayerUID _corpse) != ""}) exitWith {};
    if (!(_corpse isKindOf "CAManBase")) exitWith {};
    if (!(_caller getUnitTrait "Medic")) exitWith {};
    if ((_caller distance _corpse) > (SG317_RES_DISTANCE + 0.5)) exitWith {};
    if (!isNull (_corpse getVariable ["SG317_RES_reservedBy", objNull])) exitWith {};

    _corpse setVariable ["SG317_RES_reservedBy", _caller, true];
    _corpse setVariable ["SG317_RES_reservedAt", time, true];

    // If an AI medic was already sent to these corpses, cancel that task.
    private _aiMedic = _corpse getVariable ["SG317_AMR_assignedMedic", objNull];
    if (!isNull _aiMedic) then {
        if (!isNil "SG317_fnc_aiMedicReleaseServer") then {
            [_aiMedic, _corpse] call SG317_fnc_aiMedicReleaseServer;
        } else {
            _corpse setVariable ["SG317_AMR_assignedMedic", objNull, true];
            _aiMedic setVariable ["SG317_AMR_busy", false, true];
            _aiMedic setVariable ["SG317_AMR_patient", objNull, true];
        };
    };
};

SG317_fnc_resurrectRequestServer = {
    params ["_corpse", "_caller"];
    if (!isServer) exitWith {};
    if (isNull _corpse || {isNull _caller}) exitWith {};
    if (alive _corpse || {!alive _caller}) exitWith {
        [_corpse, _caller] call SG317_fnc_resurrectReleaseServer;
    };
    if (!(_caller getUnitTrait "Medic")) exitWith {
        [_corpse, _caller] call SG317_fnc_resurrectReleaseServer;
    };
    if ((_caller distance _corpse) > (SG317_RES_DISTANCE + 0.5)) exitWith {
        [_corpse, _caller] call SG317_fnc_resurrectReleaseServer;
    };
    if (!((_corpse getVariable ["SG317_RES_reservedBy", objNull]) isEqualTo _caller)) exitWith {};

    private _className = typeOf _corpse;
    private _spawnPos = getPosATL _corpse;
    private _direction = getDir _corpse;

    [_corpse, _caller, _className, _spawnPos, _direction] remoteExecCall ["SG317_fnc_resurrectCreateLocal", _caller];
};

SG317_fnc_addResurrectAction = {
    params ["_corpse"];
    if (!hasInterface || {isNull _corpse}) exitWith {};
    if (_corpse getVariable ["SG317_RES_actionAdded", false]) exitWith {};

    _corpse setVariable ["SG317_RES_actionAdded", true, false];

    [
        _corpse,
        "Resurrect Corpse",
        "",
        "",
        "alive _this && {!alive _target} && {_target isKindOf 'CAManBase'} && {!isPlayer _target} && {(getPlayerUID _target) isEqualTo ''} && {_this getUnitTrait 'Medic'} && {[group _this] call SG317_fnc_resurrectGroupHasRoom} && {_this distance _target <= SG317_RES_DISTANCE} && {isNull (_target getVariable ['SG317_RES_reservedBy', objNull]) || {(_target getVariable ['SG317_RES_reservedBy', objNull]) isEqualTo _this}}",
        "alive _this && {!alive _target} && {_this getUnitTrait 'Medic'} && {[group _this] call SG317_fnc_resurrectGroupHasRoom} && {_this distance _target <= SG317_RES_DISTANCE} && {isNull (_target getVariable ['SG317_RES_reservedBy', objNull]) || {(_target getVariable ['SG317_RES_reservedBy', objNull]) isEqualTo _this}}",
        {
            params ["_target", "_caller"];
            [_target, _caller] remoteExecCall ["SG317_fnc_resurrectReserveServer", 2];
            _caller playActionNow "MedicOther";
        },
        {},
        {
            params ["_target", "_caller"];
            [_target, _caller] remoteExecCall ["SG317_fnc_resurrectRequestServer", 2];
        },
        {
            params ["_target", "_caller"];
            [_target, _caller] remoteExecCall ["SG317_fnc_resurrectReleaseServer", 2];
        },
        [],
        SG317_RES_ACTION_TIME,
        9,
        true,
        false
    ] call BIS_fnc_holdActionAdd;
};

if (hasInterface) then {
    [] spawn {
        waitUntil {!isNull player};

        while {true} do {
            {
                if (!isNull _x && {!alive _x} && {_x isKindOf "CAManBase"}) then {
                    [_x] call SG317_fnc_addResurrectAction;
                };
            } forEach (allDeadMen select {_x distance player <= 25});

            sleep 2;
        };
    };
};

if (isServer) then {
    [] spawn {
        while {true} do {
            {
                private _corpse = _x;
                private _caller = _corpse getVariable ["SG317_RES_reservedBy", objNull];

                if (!isNull _caller) then {
                    private _reservedAt = _corpse getVariable ["SG317_RES_reservedAt", time];
                    if (
                        !alive _caller ||
                        {(_caller distance _corpse) > (SG317_RES_DISTANCE + 3)} ||
                        {time > (_reservedAt + SG317_RES_ACTION_TIME + 15)}
                    ) then {
                        [_corpse, _caller] call SG317_fnc_resurrectReleaseServer;
                    };
                };
            } forEach allDeadMen;

            sleep 2;
        };
    };
};
