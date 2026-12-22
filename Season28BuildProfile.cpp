// Season 28 profile - Fortnite 28.30, Chapter 5 Season 1, UE 5.4.
// EngineOffsets: RVAs verified statically against the 28.30 client exe
// (probe session Dec 21, see port-season28/PROGRESS-night1.md).
// ProcessEvent is resolved at boot by the AccessNoneNoContext anchor scan
// (literal confirmed present at rva 0xDFC8BD8); NameToString is resolved but
// never called by the server, and the IsComplete gate no longer requires it.
#include "FortniteGame/Public/Versioning/FortBuildProfile.h"

namespace
{
    FFortBuildProfile BuildChapterFiveSeasonOneProfile()
    {
        FFortBuildProfile Profile;

        Profile.DisplayName = "Fortnite 28.30 Chapter 5 Season 1";
        Profile.FortniteVersion = 28.30;
        Profile.EngineVersion = 5.4;
        Profile.Changelist = 0; // version check is disabled for this build

        // Object layout: Erbium-verified values for Fortnite >= 24.30 (UE 5.x),
        // carried to 28.30 and pending the first-boot log.
        Profile.ObjectLayout.UObjectSize = 0x28;
        Profile.ObjectLayout.UObjectClass = 0x10;
        Profile.ObjectLayout.UObjectName = 0x18;
        Profile.ObjectLayout.UObjectOuter = 0x20;
        Profile.ObjectLayout.UFieldNext = 0x28;
        Profile.ObjectLayout.UStructSuperStruct = 0x40;
        Profile.ObjectLayout.UStructChildren = 0x48;
        Profile.ObjectLayout.UStructChildProperties = 0x50;
        Profile.ObjectLayout.UStructPropertiesSize = 0x58;
        Profile.ObjectLayout.UFunctionFlags = 0xB0;
        Profile.ObjectLayout.UFunctionExec = 0xD8;
        Profile.ObjectLayout.UPropertyElementSize = 0x2C;
        Profile.ObjectLayout.UPropertyFlags = 0x30;
        Profile.ObjectLayout.UPropertyOffsetInternal = 0x3C;
        Profile.ObjectLayout.UBoolPropertyFieldMask = 0x6B;
        Profile.ObjectLayout.FFieldNext = 0x18;
        Profile.ObjectLayout.FFieldName = 0x20;
        Profile.ObjectLayout.ObjectItemStride = 0x18;
        Profile.ObjectLayout.bChunkedObjectArray = true;
        Profile.ObjectLayout.ObjectsPerChunk = 64 * 1024 / 0x18;

        // Asset paths are season-13 placeholders; anything unresolvable is
        // logged and skipped at boot rather than crashing. Verified against
        // the 28.30 dump in the next session.
        Profile.AssetPaths.MapName = "Athena_Terrain";
        Profile.AssetPaths.GameModeClassPath = "";
        Profile.AssetPaths.PlayerPawnClassPath = "Class /Game/Athena/PlayerPawn_Athena.PlayerPawn_Athena_C";
        Profile.AssetPaths.PlayerPawnFallbackClass = "FortniteGame.FortPlayerPawnAthena";
        Profile.AssetPaths.WarmupPlayerStartClass = "FortPlayerStartWarmup";
        Profile.AssetPaths.AircraftClass = "FortAthenaAircraft";
        Profile.AssetPaths.DefaultHeadPart = "CustomCharacterPart F_Med_Head1.F_Med_Head1";
        Profile.AssetPaths.DefaultBodyPart = "CustomCharacterPart F_Med_Soldier_01.F_Med_Soldier_01";
        Profile.AssetPaths.DefaultPickaxe = "WID_Harvest_Pickaxe_Athena_C_T01";
        Profile.AssetPaths.WoodResource = "AthenaWoodItemDefinition WoodItemData.WoodItemData";
        Profile.AssetPaths.StoneResource = "AthenaStoneItemDefinition StoneItemData.StoneItemData";
        Profile.AssetPaths.MetalResource = "AthenaMetalItemDefinition MetalItemData.MetalItemData";
        Profile.AssetPaths.ItemListStructPath = "ScriptStruct FortniteGame.FortItemList";
        Profile.AssetPaths.ItemEntryStructPath = "ScriptStruct FortniteGame.FortItemEntry";

        // Chapter 5 still ships the Phoebe bot classes (paths pending the dump).
        Profile.AI.BotPawnClassPath = "Class /Game/Athena/AI/Phoebe/BP_PlayerPawn_Athena_Phoebe.BP_PlayerPawn_Athena_Phoebe_C";
        Profile.AI.BotControllerClassPath = "Class /Game/Athena/AI/Phoebe/BP_PhoebePlayerController.BP_PhoebePlayerController_C";
        Profile.AI.AIDirectorClassPath = "FortniteGame.AthenaAIDirector";
        Profile.AI.ServerBotManagerClassPath = "FortniteGame.FortServerBotManagerAthena";
        Profile.AI.BotMutatorClassPath = "FortniteGame.FortAthenaMutator_Bots";
        Profile.AI.BotLoadout = { "WID_Harvest_Pickaxe_Athena_C_T01" }; // TODO: C5S1 loadouts

        Profile.AbilitySets = {}; // TODO: fill from the 28.30 dump (GAB_Athena_* sets)

        Profile.SafeZonePhases = {}; // TODO: copy from a 28.30 config dump
        Profile.KnownPlaylists = { "Playlist_DefaultSolo", "Playlist_DefaultDuo", "Playlist_DefaultSquad" };

        Profile.FallbackSpawnLocation = FVector(0.0f, 0.0f, 3284.0f);
        Profile.MapRadius = 125000.0f;
        Profile.AircraftAltitude = 12000.0f;
        Profile.SkydiveDropHeight = 10000.0f;

        Profile.AircraftFlightSeconds = 45.0f;
        Profile.SafeZoneStartDelaySeconds = 30.0f;
        Profile.EndOfMatchDelaySeconds = 15.0f;

        Profile.StartingHealth = 100.0f;
        Profile.StartingShield = 0.0f;
        Profile.MaxHealth = 100.0f;
        Profile.MaxShield = 100.0f;
        Profile.BackpackSize = 5;

        Profile.EngineOffsets.ObjectArray = 0x1176AB00;
        Profile.EngineOffsets.StaticFindObject = 0x12933D0;
        Profile.EngineOffsets.StaticLoadObject = 0x19EDA64;
        Profile.EngineOffsets.NameConstructor = 0x10660AC;
        Profile.EngineOffsets.MemoryRealloc = 0x43DC21C;
        Profile.EngineOffsets.SpawnActor = 0x1999190;
        // Resolved at boot by the anchor scans, so left at 0 here.
        Profile.EngineOffsets.ProcessEvent = 0;
        Profile.EngineOffsets.NameToString = 0;

        return Profile;
    }
}

bool FFortAIDefinition::HasExplicitSpawnLocation() const
{
    return SpawnLocation.SizeSquared() > 1.0f;
}

bool FAIProfile::IsSupported() const
{
    return !BotPawnClassPath.empty() && !BotControllerClassPath.empty();
}

bool FObjectLayoutProfile::UsesFieldProperties() const
{
    return UStructChildProperties >= 0;
}

std::string FFortBuildProfile::ResolvePlaylistPath(std::string_view Identifier) const
{
    if (Identifier.find('.') != std::string_view::npos)
    {
        return std::string(Identifier);
    }

    return "FortPlaylistAthena " + std::string(Identifier) + '.' + std::string(Identifier);
}

std::string FFortBuildProfile::Describe() const
{
    return DisplayName + " (changelist " + std::to_string(Changelist) + ", engine " + std::to_string(EngineVersion) + ")";
}

const FFortBuildProfile& GetActiveBuildProfile()
{
    static const FFortBuildProfile Profile = BuildChapterFiveSeasonOneProfile();
    return Profile;
}
