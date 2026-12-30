#nullable enable
#pragma warning disable CS0108, CS0109, CS1591
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace Kinemium;

public static class Enum
{
    public enum AccessModifierType : long
    {
        Allow = 0,
        Deny = 1,
    }
    public enum AccessoryType : long
    {
        Unknown = 0,
        Hat = 1,
        Hair = 2,
        Face = 3,
        Neck = 4,
        Shoulder = 5,
        Front = 6,
        Back = 7,
        Waist = 8,
        TShirt = 9,
        Shirt = 10,
        Pants = 11,
        Jacket = 12,
        Sweater = 13,
        Shorts = 14,
        LeftShoe = 15,
        RightShoe = 16,
        DressSkirt = 17,
        Eyebrow = 18,
        Eyelash = 19,
    }
    public enum ActionOnAutoResumeSync : long
    {
        DontResume = 0,
        KeepStudio = 1,
        KeepLocal = 2,
    }
    public enum ActionOnStopSync : long
    {
        AlwaysAsk = 0,
        KeepLocalFiles = 1,
        DeleteLocalFiles = 2,
    }
    public enum ActionType : long
    {
        Nothing = 0,
        Pause = 1,
        Lose = 2,
        Draw = 3,
        Win = 4,
    }
    public enum ActuatorRelativeTo : long
    {
        Attachment0 = 0,
        Attachment1 = 1,
        World = 2,
    }
    public enum ActuatorType : long
    {
        None = 0,
        Motor = 1,
        Servo = 2,
    }
    public enum AdAvailabilityResult : long
    {
        IsAvailable = 1,
        DeviceIneligible = 2,
        ExperienceIneligible = 3,
        InternalError = 4,
        NoFill = 5,
        PlayerIneligible = 6,
        PublisherIneligible = 7,
    }
    public enum AdEventType : long
    {
        RewardedAdLoaded = 3,
        RewardedAdGrant = 4,
        RewardedAdUnloaded = 5,
        VideoLoaded = 0,
        VideoRemoved = 1,
        UserCompletedVideo = 2,
    }
    public enum AdFormat : long
    {
        RewardedVideo = 0,
    }
    public enum AdShape : long
    {
        HorizontalRectangle = 1,
    }
    public enum AdTeleportMethod : long
    {
        Undefined = 0,
        PortalForward = 1,
        InGameMenuBackButton = 2,
        UIBackButton = 3,
    }
    public enum AdUIEventType : long
    {
        AdLabelClicked = 0,
        VolumeButtonClicked = 1,
        FullscreenButtonClicked = 2,
        PlayButtonClicked = 3,
        PauseButtonClicked = 4,
        CloseButtonClicked = 5,
        WhyThisAdClicked = 6,
        PlayEventTriggered = 7,
        PauseEventTriggered = 8,
    }
    public enum AdUIType : long
    {
        None = 0,
        Image = 1,
        Video = 2,
    }
    public enum AdUnitStatus : long
    {
        Inactive = 0,
        Active = 1,
    }
    public enum AdornCullingMode : long
    {
        Automatic = 0,
        Never = 1,
    }
    public enum AdornShading : long
    {
        Default = 0,
        Shaded = 1,
        XRay = 2,
        XRayShaded = 3,
        AlwaysOnTop = 4,
    }
    public enum AerodynamicsAtmosphere : long
    {
        Legacy = 0,
        Standard = 1,
    }
    public enum AerodynamicsMode : long
    {
        Auto = 0,
        DragOnly = 1,
        Wing = 2,
        Disabled = 3,
    }
    public enum AerodynamicsNormalAxis : long
    {
        Auto = 0,
        X = 1,
        Y = 2,
        Z = 3,
    }
    public enum AlignType : long
    {
        PrimaryAxisParallel = 2,
        PrimaryAxisPerpendicular = 3,
        PrimaryAxisLookAt = 4,
        AllAxes = 5,
        Parallel = 0,
        Perpendicular = 1,
    }
    public enum AlphaMode : long
    {
        Overlay = 0,
        Transparency = 1,
        TintMask = 2,
        Opaque = 3,
    }
    public enum AnalyticsCustomFieldKeys : long
    {
        CustomField01 = 0,
        CustomField02 = 1,
        CustomField03 = 2,
    }
    public enum AnalyticsEconomyAction : long
    {
        Default = 0,
        Acquire = 1,
        Spend = 2,
    }
    public enum AnalyticsEconomyFlowType : long
    {
        Sink = 0,
        Source = 1,
    }
    public enum AnalyticsEconomyTransactionType : long
    {
        IAP = 0,
        Shop = 1,
        Gameplay = 2,
        ContextualPurchase = 3,
        TimedReward = 4,
        Onboarding = 5,
    }
    public enum AnalyticsLogLevel : long
    {
        Trace = 0,
        Debug = 1,
        Information = 2,
        Warning = 3,
        Error = 4,
        Fatal = 5,
    }
    public enum AnalyticsProgressionStatus : long
    {
        Default = 0,
        Begin = 1,
        Complete = 2,
        Abandon = 3,
        Fail = 4,
    }
    public enum AnalyticsProgressionType : long
    {
        Custom = 0,
        Start = 1,
        Fail = 2,
        Complete = 3,
    }
    public enum AnimationClipFromVideoStatus : long
    {
        Initializing = 0,
        Pending = 1,
        Processing = 2,
        ErrorGeneric = 4,
        Success = 6,
        ErrorVideoTooLong = 7,
        ErrorNoPersonDetected = 8,
        ErrorVideoUnstable = 9,
        Timeout = 10,
        Cancelled = 11,
        ErrorMultiplePeople = 12,
        ErrorUploadingVideo = 2001,
    }
    public enum AnimationNodeBlend2DInputMode : long
    {
        Cartesian = 0,
        Polar = 1,
    }
    public enum AnimationNodeInterruptible : long
    {
        Always = 0,
        ClipFinished = 1,
        Expression = 2,
    }
    public enum AnimationNodePlayMode : long
    {
        Loop = 0,
        PingPong = 1,
        OnceAndHold = 2,
        OnceAndReset = 3,
    }
    public enum AnimationNodeTransitionType : long
    {
        CrossFade = 0,
        InertialBlend = 1,
        DeadBlend = 2,
    }
    public enum AnimationNodeType : long
    {
        InvalidNode = 0,
        AddNode = 1,
        BlendNode = 2,
        Blend1DNode = 3,
        Blend2DNode = 4,
        ClipNode = 5,
        GraphOutput = 6,
        MaskNode = 7,
        PrioritySelectNode = 8,
        RandomSequenceNode = 9,
        SelectNode = 10,
        SequenceNode = 11,
        SpeedNode = 12,
        SubtractNode = 13,
    }
    public enum AnimationNodeWaitFor : long
    {
        ClipFinished = 0,
        Expression = 1,
    }
    public enum AnimationPriority : long
    {
        Core = 1000,
        Idle = 0,
        Movement = 1,
        Action = 2,
        Action2 = 3,
        Action3 = 4,
        Action4 = 5,
    }
    public enum AnimatorRetargetingMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum AnnotationChannelContentPreference : long
    {
        None = 0,
        All = 1,
        Unknown = 2,
    }
    public enum AnnotationEditingMode : long
    {
        None = 0,
        PlacingNew = 1,
        WritingNew = 2,
    }
    public enum AnnotationPlaceContentPreference : long
    {
        None = 0,
        All = 1,
        MentionsAndReplies = 2,
        Unknown = 3,
    }
    public enum AnnotationRequestStatus : long
    {
        Success = 0,
        Loading = 1,
        ErrorInternalFailure = 2,
        ErrorNotFound = 3,
        ErrorModerated = 4,
    }
    public enum AnnotationRequestType : long
    {
        Unknown = 0,
        Create = 1,
        Resolve = 2,
        Delete = 3,
        Edit = 4,
    }
    public enum AntiAliasing : long
    {
        Disabled = 0,
        Enabled = 1,
    }
    public enum AppLifecycleManagerState : long
    {
        Detached = 0,
        Active = 1,
        Inactive = 2,
        Hidden = 3,
    }
    public enum AppShellActionType : long
    {
        None = 0,
        OpenApp = 1,
        TapChatTab = 2,
        TapConversationEntry = 3,
        TapAvatarTab = 4,
        ReadConversation = 5,
        TapGamePageTab = 6,
        TapHomePageTab = 7,
        GamePageLoaded = 8,
        HomePageLoaded = 9,
        AvatarEditorPageLoaded = 10,
    }
    public enum AppShellFeature : long
    {
        None = 0,
        Chat = 1,
        AvatarEditor = 2,
        GamePage = 3,
        HomePage = 4,
        More = 5,
        Landing = 6,
    }
    public enum AppUpdateStatus : long
    {
        Unknown = 0,
        NotSupported = 1,
        Failed = 2,
        NotAvailable = 3,
        Available = 4,
        AvailableBoundChannel = 5,
        AvailableBetaProgram = 6,
    }
    public enum ApplyStrokeMode : long
    {
        Contextual = 0,
        Border = 1,
    }
    public enum AspectType : long
    {
        FitWithinMaxSize = 0,
        ScaleWithParentSize = 1,
    }
    public enum AssetCreatorType : long
    {
        User = 0,
        Group = 1,
    }
    public enum AssetFetchStatus : long
    {
        Success = 0,
        Failure = 1,
        None = 2,
        Loading = 3,
        TimedOut = 4,
    }
    public enum AssetType : long
    {
        Image = 1,
        TShirt = 2,
        Audio = 3,
        Mesh = 4,
        Lua = 5,
        Hat = 8,
        Place = 9,
        Model = 10,
        Shirt = 11,
        Pants = 12,
        Decal = 13,
        Head = 17,
        Face = 18,
        Gear = 19,
        Badge = 21,
        Animation = 24,
        Torso = 27,
        RightArm = 28,
        LeftArm = 29,
        LeftLeg = 30,
        RightLeg = 31,
        Package = 32,
        GamePass = 34,
        Plugin = 38,
        MeshPart = 40,
        HairAccessory = 41,
        FaceAccessory = 42,
        NeckAccessory = 43,
        ShoulderAccessory = 44,
        FrontAccessory = 45,
        BackAccessory = 46,
        WaistAccessory = 47,
        ClimbAnimation = 48,
        DeathAnimation = 49,
        FallAnimation = 50,
        IdleAnimation = 51,
        JumpAnimation = 52,
        RunAnimation = 53,
        SwimAnimation = 54,
        WalkAnimation = 55,
        PoseAnimation = 56,
        EmoteAnimation = 61,
        Video = 62,
        TShirtAccessory = 64,
        ShirtAccessory = 65,
        PantsAccessory = 66,
        JacketAccessory = 67,
        SweaterAccessory = 68,
        ShortsAccessory = 69,
        LeftShoeAccessory = 70,
        RightShoeAccessory = 71,
        DressSkirtAccessory = 72,
        FontFamily = 73,
        EyebrowAccessory = 76,
        EyelashAccessory = 77,
        MoodAnimation = 78,
        DynamicHead = 79,
        FaceMakeup = 88,
        LipMakeup = 89,
        EyeMakeup = 90,
        EarAccessory = 57,
        EyeAccessory = 58,
    }
    public enum AssetTypeVerification : long
    {
        Default = 1,
        ClientOnly = 2,
        Always = 3,
    }
    public enum AudioApiRollout : long
    {
        Disabled = 0,
        Automatic = 1,
        Enabled = 2,
    }
    public enum AudioBackend : long
    {
        RAUDIO = 0,
        MiniAudio = 1,
    }
    public enum AudioChannelLayout : long
    {
        Mono = 0,
        Stereo = 1,
        Quad = 2,
        Surround_5 = 3,
        Surround_5_1 = 4,
        Surround_7_1 = 5,
        Surround_7_1_4 = 6,
    }
    public enum AudioFilterType : long
    {
        Peak = 0,
        LowShelf = 1,
        HighShelf = 2,
        Lowpass12dB = 3,
        Lowpass24dB = 4,
        Lowpass48dB = 5,
        Highpass12dB = 6,
        Highpass24dB = 7,
        Highpass48dB = 8,
        Bandpass = 9,
        Notch = 10,
        Lowpass6dB = 11,
    }
    public enum AudioSimulationFidelity : long
    {
        None = 0,
        Automatic = 1,
    }
    public enum AudioSubType : long
    {
        Music = 1,
        SoundEffect = 2,
    }
    public enum AudioWindowSize : long
    {
        Small = 0,
        Medium = 1,
        Large = 2,
    }
    public enum AuthorityMode : long
    {
        Server = 0,
        Automatic = 1,
    }
    public enum AutoIndentRule : long
    {
        Off = 0,
        Absolute = 1,
        Relative = 2,
    }
    public enum AutomaticSize : long
    {
        None = 0,
        X = 1,
        Y = 2,
        XY = 3,
    }
    public enum AvatarAssetType : long
    {
        TShirt = 2,
        Hat = 8,
        Shirt = 11,
        Pants = 12,
        Head = 17,
        Face = 18,
        Gear = 19,
        Torso = 27,
        RightArm = 28,
        LeftArm = 29,
        LeftLeg = 30,
        RightLeg = 31,
        HairAccessory = 41,
        FaceAccessory = 42,
        NeckAccessory = 43,
        ShoulderAccessory = 44,
        FrontAccessory = 45,
        BackAccessory = 46,
        WaistAccessory = 47,
        ClimbAnimation = 48,
        FallAnimation = 50,
        IdleAnimation = 51,
        JumpAnimation = 52,
        RunAnimation = 53,
        SwimAnimation = 54,
        WalkAnimation = 55,
        MoodAnimation = 78,
        EmoteAnimation = 61,
        TShirtAccessory = 64,
        ShirtAccessory = 65,
        PantsAccessory = 66,
        JacketAccessory = 67,
        SweaterAccessory = 68,
        ShortsAccessory = 69,
        LeftShoeAccessory = 70,
        RightShoeAccessory = 71,
        DressSkirtAccessory = 72,
        EyebrowAccessory = 76,
        EyelashAccessory = 77,
        DynamicHead = 79,
        FaceMakeup = 88,
        LipMakeup = 89,
        EyeMakeup = 90,
    }
    public enum AvatarChatServiceFeature : long
    {
        None = 0,
        UniverseAudio = 1,
        UniverseVideo = 2,
        PlaceAudio = 4,
        PlaceVideo = 8,
        UserAudioEligible = 16,
        UserAudio = 32,
        UserVideoEligible = 64,
        UserVideo = 128,
        UserBanned = 256,
        UserVerifiedForVoice = 512,
    }
    public enum AvatarContextMenuOption : long
    {
        Friend = 0,
        Chat = 1,
        Emote = 2,
        InspectMenu = 3,
    }
    public enum AvatarGenerationError : long
    {
        None = 0,
        Unknown = 1,
        DownloadFailed = 2,
        Canceled = 3,
        Offensive = 4,
        Timeout = 5,
        JobNotFound = 6,
    }
    public enum AvatarItemType : long
    {
        Asset = 1,
        Bundle = 2,
    }
    public enum AvatarPromptResult : long
    {
        Success = 1,
        PermissionDenied = 2,
        Failed = 3,
    }
    public enum AvatarSettingsAccessoryLimitMethod : long
    {
        Scale = 0,
        Remove = 1,
        PreviewScale = 2,
        PreviewRemove = 3,
    }
    public enum AvatarSettingsAccessoryMode : long
    {
        PlayerChoice = 0,
        CustomLimit = 1,
    }
    public enum AvatarSettingsAnimationClipsMode : long
    {
        PlayerChoice = 0,
        CustomClips = 1,
    }
    public enum AvatarSettingsAnimationPacksMode : long
    {
        PlayerChoice = 0,
        StandardR15 = 1,
        StandardR6 = 2,
    }
    public enum AvatarSettingsAppearanceMode : long
    {
        PlayerChoice = 0,
        CustomParts = 1,
        CustomBody = 2,
    }
    public enum AvatarSettingsBuildMode : long
    {
        PlayerChoice = 0,
        CustomBuild = 1,
    }
    public enum AvatarSettingsClothingMode : long
    {
        PlayerChoice = 0,
        CustomLimit = 1,
    }
    public enum AvatarSettingsCollisionMode : long
    {
        Default = 0,
        SingleCollider = 1,
        Legacy = 2,
    }
    public enum AvatarSettingsCustomAccessoryMode : long
    {
        PlayerChoice = 0,
        CustomAccessories = 1,
    }
    public enum AvatarSettingsCustomBodyType : long
    {
        AvatarReference = 0,
        BundleId = 1,
    }
    public enum AvatarSettingsCustomClothingMode : long
    {
        PlayerChoice = 0,
        CustomClothing = 1,
    }
    public enum AvatarSettingsHitAndTouchDetectionMode : long
    {
        UseParts = 0,
        UseCollider = 1,
    }
    public enum AvatarSettingsJumpMode : long
    {
        JumpHeight = 0,
        JumpPower = 1,
    }
    public enum AvatarSettingsLegacyCollisionMode : long
    {
        R6Colliders = 0,
        InnerBoxColliders = 1,
    }
    public enum AvatarSettingsScaleMode : long
    {
        PlayerChoice = 0,
        CustomScale = 1,
    }
    public enum AvatarThumbnailCustomizationType : long
    {
        Closeup = 1,
        FullBody = 2,
    }
    public enum AvatarUnificationMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum Axis : long
    {
        X = 0,
        Y = 1,
        Z = 2,
    }
    public enum BenefitType : long
    {
        DeveloperProduct = 0,
        AvatarAsset = 1,
        AvatarBundle = 2,
    }
    public enum BinType : long
    {
        Script = 0,
        GameTool = 1,
        Grab = 2,
        Clone = 3,
        Hammer = 4,
    }
    public enum BodyPart : long
    {
        Head = 0,
        Torso = 1,
        LeftArm = 2,
        RightArm = 3,
        LeftLeg = 4,
        RightLeg = 5,
    }
    public enum BodyPartR15 : long
    {
        Head = 0,
        UpperTorso = 1,
        LowerTorso = 2,
        LeftFoot = 3,
        LeftLowerLeg = 4,
        LeftUpperLeg = 5,
        RightFoot = 6,
        RightLowerLeg = 7,
        RightUpperLeg = 8,
        LeftHand = 9,
        LeftLowerArm = 10,
        LeftUpperArm = 11,
        RightHand = 12,
        RightLowerArm = 13,
        RightUpperArm = 14,
        RootPart = 15,
        Unknown = 17,
    }
    public enum BodySleepState2D : long
    {
        Awake = 0,
        Sleeping = 1,
    }
    public enum BodyType2D : long
    {
        Static = 0,
        Kinematic = 1,
        Dynamic = 2,
    }
    public enum BorderMode : long
    {
        Outline = 0,
        Middle = 1,
        Inset = 2,
    }
    public enum BorderStrokePosition : long
    {
        Outer = 0,
        Center = 1,
        Inner = 2,
    }
    public enum BreakReason : long
    {
        Other = 0,
        Error = 1,
        SpecialBreakpoint = 2,
        UserBreakpoint = 3,
    }
    public enum BreakpointRemoveReason : long
    {
        Requested = 0,
        ScriptChanged = 1,
        ScriptRemoved = 2,
    }
    public enum BulkMoveMode : long
    {
        FireAllEvents = 0,
        FireCFrameChanged = 1,
    }
    public enum BundleType : long
    {
        BodyParts = 1,
        Animations = 2,
        Shoes = 3,
        DynamicHead = 4,
        DynamicHeadAvatar = 5,
    }
    public enum Button : long
    {
        Jump = 32,
        Dismount = 8,
    }
    public enum CageType : long
    {
        Inner = 0,
        Outer = 1,
    }
    public enum CameraMode : long
    {
        Classic = 0,
        LockFirstPerson = 1,
    }
    public enum CameraPanMode : long
    {
        Classic = 0,
        EdgeBump = 1,
    }
    public enum CameraSpeedAdjustBinding : long
    {
        None = 0,
        RmbScroll = 1,
        AltScroll = 2,
    }
    public enum CameraType : long
    {
        Custom = 0,
        Scriptable = 1,
        Orbital = 2,
        FirstPerson = 3,
        ThirdPerson = 4,
        Follow = 5,
        Shoulder = 8,
        TopDown = 9,
        Isometric = 10,
    }
    public enum CaptureGalleryPermission : long
    {
        ReadAndUpload = 0,
    }
    public enum CaptureType : long
    {
        Screenshot = 1,
        Video = 2,
    }
    public enum CellBlock : long
    {
        Solid = 0,
        VerticalWedge = 1,
        CornerWedge = 2,
        InverseCornerWedge = 3,
        HorizontalWedge = 4,
    }
    public enum CellMaterial : long
    {
        Empty = 0,
        Grass = 1,
        Sand = 2,
        Brick = 3,
        Granite = 4,
        Asphalt = 5,
        Iron = 6,
        Aluminum = 7,
        Gold = 8,
        WoodPlank = 9,
        WoodLog = 10,
        Gravel = 11,
        CinderBlock = 12,
        MossyStone = 13,
        Cement = 14,
        RedPlastic = 15,
        BluePlastic = 16,
        Water = 17,
    }
    public enum CellOrientation : long
    {
        NegZ = 0,
        X = 1,
        Z = 2,
        NegX = 3,
    }
    public enum CenterDialogType : long
    {
        UnsolicitedDialog = 1,
        PlayerInitiatedDialog = 2,
        ModalDialog = 3,
        QuitDialog = 4,
    }
    public enum CharacterControlMode : long
    {
        Default = 0,
        Legacy = 1,
        NoCharacterController = 2,
        LuaCharacterController = 3,
    }
    public enum ChatCallbackType : long
    {
        OnCreatingChatWindow = 1,
        OnClientSendingMessage = 2,
        OnClientFormattingMessage = 3,
        OnServerReceivingMessage = 17,
    }
    public enum ChatColor : long
    {
        Blue = 0,
        Green = 1,
        Red = 2,
        White = 3,
    }
    public enum ChatMode : long
    {
        Menu = 0,
        TextAndMenu = 1,
    }
    public enum ChatPrivacyMode : long
    {
        AllUsers = 0,
        NoOne = 1,
        Friends = 2,
    }
    public enum ChatRestrictionStatus : long
    {
        Unknown = 0,
        NotRestricted = 1,
        Restricted = 2,
    }
    public enum ChatStyle : long
    {
        Classic = 0,
        Bubble = 1,
        ClassicAndBubble = 2,
    }
    public enum ChatVersion : long
    {
        LegacyChatService = 0,
        TextChatService = 1,
    }
    public enum ClientAnimatorThrottlingMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum CloseReason : long
    {
        Unknown = 0,
        DeveloperShutdown = 2,
        DeveloperUpdate = 3,
        ServerEmpty = 4,
        OutOfMemory = 5,
    }
    public enum ClothType : long
    {
        Flat = 0,
        Curtain = 1,
        Flag = 2,
        Hammock = 3,
        Cape = 4,
        Custom = 5,
    }
    public enum CollaboratorStatus : long
    {
        None = 0,
        Editing3D = 1,
        Scripting = 2,
        PrivateScripting = 3,
    }
    public enum CollisionDetection2D : long
    {
        Discrete = 0,
        Continuous = 1,
    }
    public enum CollisionFidelity : long
    {
        Default = 0,
        Hull = 1,
        Box = 2,
        PreciseConvexDecomposition = 3,
        TriangleMesh = 4,
    }
    public enum CollisionGroup : long
    {
        Default = 0,
        Player = 1,
        World = 2,
        Sensor = 3,
    }
    public enum CommandPermission : long
    {
        Plugin = 0,
        LocalUser = 1,
    }
    public enum CompileTarget : long
    {
        Client = 0,
        CoreScript = 1,
        Studio = 2,
        CoreScriptRaw = 3,
    }
    public enum CompletionAcceptanceBehavior : long
    {
        Insert = 0,
        Replace = 1,
        ReplaceOnEnterInsertOnTab = 2,
        InsertOnEnterReplaceOnTab = 3,
    }
    public enum CompletionItemKind : long
    {
        Text = 1,
        Method = 2,
        Function = 3,
        Constructor = 4,
        Field = 5,
        Variable = 6,
        Class = 7,
        Interface = 8,
        Module = 9,
        Property = 10,
        Unit = 11,
        Value = 12,
        Enum = 13,
        Keyword = 14,
        Snippet = 15,
        Color = 16,
        File = 17,
        Reference = 18,
        Folder = 19,
        EnumMember = 20,
        Constant = 21,
        Struct = 22,
        Event = 23,
        Operator = 24,
        TypeParameter = 25,
    }
    public enum CompletionItemTag : long
    {
        Deprecated = 1,
        IncorrectIndexType = 2,
        PluginPermissions = 3,
        CommandLinePermissions = 4,
        AddParens = 6,
        PutCursorInParens = 7,
        TypeCorrect = 8,
        ClientServerBoundaryViolation = 9,
        Invalidated = 10,
        PutCursorBeforeEnd = 11,
    }
    public enum CompletionTriggerKind : long
    {
        Invoked = 1,
        TriggerCharacter = 2,
        TriggerForIncompleteCompletions = 3,
    }
    public enum CompositeValueCurveType : long
    {
        ColorRGB = 0,
        ColorHSV = 1,
        NumberRange = 2,
        Rect = 3,
        UDim = 4,
        UDim2 = 5,
        Vector2 = 6,
        Vector3 = 7,
    }
    public enum CompressionAlgorithm : long
    {
        Zstd = 0,
        Zlib = 1,
        lz4 = 3,
        flate = 4,
        brotli = 5,
    }
    public enum ComputerCameraMovementMode : long
    {
        Default = 0,
        Classic = 1,
        Follow = 2,
        Orbital = 3,
        CameraToggle = 4,
    }
    public enum ComputerMovementMode : long
    {
        Default = 0,
        KeyboardMouse = 1,
        ClickToMove = 2,
    }
    public enum ConfigSnapshotErrorState : long
    {
        None = 0,
        LoadFailed = 1,
    }
    public enum ConnectionError : long
    {
        OK = 0,
        Unknown = 1,
        ConnectErrors = 2,
        AlreadyConnected = 3,
        NoFreeIncomingConnections = 4,
        ConnectionBanned = 5,
        InvalidPassword = 6,
        IncompatibleProtocolVersion = 7,
        IPRecentlyConnected = 8,
        OurSystemRequiresSecurity = 9,
        SecurityKeyMismatch = 10,
        DisconnectErrors = 256,
        DisconnectBadhash = 257,
        DisconnectSecurityKeyMismatch = 258,
        DisconnectProtocolMismatch = 259,
        DisconnectReceivePacketError = 260,
        DisconnectReceivePacketStreamError = 261,
        DisconnectSendPacketError = 262,
        DisconnectIllegalTeleport = 263,
        DisconnectDuplicatePlayer = 264,
        DisconnectDuplicateTicket = 265,
        DisconnectTimeout = 266,
        DisconnectLuaKick = 267,
        DisconnectOnRemoteSysStats = 268,
        DisconnectHashTimeout = 269,
        DisconnectCloudEditKick = 270,
        DisconnectPlayerless = 271,
        DisconnectNewSecurityKeyMismatch = 272,
        DisconnectEvicted = 273,
        DisconnectDevMaintenance = 274,
        DisconnectRejoin = 276,
        DisconnectConnectionLost = 277,
        DisconnectIdle = 278,
        DisconnectRaknetErrors = 279,
        DisconnectWrongVersion = 280,
        DisconnectBySecurityPolicy = 281,
        DisconnectBlockedIP = 282,
        DisconnectClientFailure = 284,
        DisconnectClientRequest = 285,
        DisconnectPrivateServerKickout = 286,
        DisconnectModeratedGame = 287,
        ServerShutdown = 288,
        ReplicatorTimeout = 290,
        PlayerRemoved = 291,
        DisconnectOutOfMemoryKeepPlayingLeave = 292,
        DisconnectRomarkEndOfTest = 293,
        DisconnectCollaboratorPermissionRevoked = 294,
        DisconnectCollaboratorUnderage = 295,
        NetworkInternal = 296,
        NetworkSend = 297,
        NetworkTimeout = 298,
        NetworkMisbehavior = 299,
        NetworkSecurity = 300,
        ReplacementReady = 301,
        ServerEmpty = 302,
        PhantomFreeze = 303,
        AndroidAnticheatKick = 304,
        AndroidEmulatorKick = 305,
        AndroidRootedKick = 306,
        ScreentimeLockoutKick = 307,
        DisconnectionNotification = 308,
        DisconnectVerboselyModeratedGame = 309,
        PlacelaunchErrors = 512,
        PlacelaunchDisabled = 515,
        PlacelaunchError = 516,
        PlacelaunchGameEnded = 517,
        PlacelaunchGameFull = 518,
        PlacelaunchUserLeft = 522,
        PlacelaunchRestricted = 523,
        PlacelaunchUnauthorized = 524,
        PlacelaunchFlooded = 525,
        PlacelaunchHashExpired = 526,
        PlacelaunchHashException = 527,
        PlacelaunchPartyCannotFit = 528,
        PlacelaunchHttpError = 529,
        PlacelaunchUserPrivacyUnauthorized = 533,
        PlacelaunchCreatorBan = 600,
        PlacelaunchCustomMessage = 610,
        PlacelaunchOtherError = 611,
        TeleportErrors = 768,
        TeleportFailure = 769,
        TeleportGameNotFound = 770,
        TeleportGameEnded = 771,
        TeleportGameFull = 772,
        TeleportUnauthorized = 773,
        TeleportFlooded = 774,
        TeleportIsTeleporting = 775,
    }
    public enum ConnectionState : long
    {
        Connected = 0,
        Disconnected = 1,
    }
    public enum ConstraintType : long
    {
        Weld = 0,
        BallSocket = 1,
        Hinge = 2,
        Prismatic = 3,
        Spring = 4,
        Rope = 5,
    }
    public enum ContactState2D : long
    {
        Begin = 0,
        Persist = 1,
        End = 2,
    }
    public enum ContentSourceType : long
    {
        None = 0,
        Uri = 1,
        Object = 2,
        Opaque = 3,
    }
    public enum ContextActionPriority : long
    {
        Low = 1000,
        Medium = 2000,
        High = 3000,
    }
    public enum ContextActionResult : long
    {
        Sink = 0,
        Pass = 1,
    }
    public enum ControlMode : long
    {
        Classic = 0,
        MouseLockSwitch = 1,
    }
    public enum CoreGuiType : long
    {
        PlayerList = 0,
        Health = 1,
        Backpack = 2,
        Chat = 3,
        All = 4,
        EmotesMenu = 5,
        SelfView = 6,
    }
    public enum CreateAssetResult : long
    {
        Success = 1,
        PermissionDenied = 2,
        UploadFailed = 3,
        Unknown = 4,
    }
    public enum CreateOutfitFailure : long
    {
        InvalidName = 1,
        OutfitLimitReached = 2,
        Other = 3,
    }
    public enum CreatorType : long
    {
        User = 0,
        Group = 1,
    }
    public enum CreatorTypeFilter : long
    {
        User = 0,
        Group = 1,
        All = 2,
    }
    public enum CustomCameraMode : long
    {
        Default = 0,
        Classic = 1,
        Follow = 2,
    }
    public enum DataStoreRequestType : long
    {
        GetAsync = 0,
        SetIncrementAsync = 1,
        UpdateAsync = 2,
        GetSortedAsync = 3,
        SetIncrementSortedAsync = 4,
        OnUpdate = 5,
        ListAsync = 6,
        GetVersionAsync = 7,
        RemoveVersionAsync = 8,
        StandardRead = 9,
        StandardWrite = 10,
        StandardList = 11,
        StandardRemove = 12,
        OrderedRead = 13,
        OrderedWrite = 14,
        OrderedList = 15,
        OrderedRemove = 16,
    }
    public enum DebuggerEndReason : long
    {
        ClientRequest = 0,
        Timeout = 1,
        InvalidHost = 2,
        Disconnected = 3,
        ServerShutdown = 4,
        ServerProtocolMismatch = 5,
        ConfigurationFailed = 6,
        RpcError = 7,
    }
    public enum DebuggerExceptionBreakMode : long
    {
        Never = 0,
        Always = 1,
        Unhandled = 2,
    }
    public enum DebuggerFrameType : long
    {
        C = 0,
        Lua = 1,
    }
    public enum DebuggerPauseReason : long
    {
        Unknown = 0,
        Requested = 1,
        Breakpoint = 2,
        Exception = 3,
        SingleStep = 4,
        Entrypoint = 5,
    }
    public enum DebuggerStatus : long
    {
        Success = 0,
        Timeout = 1,
        ConnectionLost = 2,
        InvalidResponse = 3,
        InternalError = 4,
        InvalidState = 5,
        RpcError = 6,
        InvalidArgument = 7,
        ConnectionClosed = 8,
    }
    public enum DefaultScriptSyncFileType : long
    {
        Lua = 0,
        Luau = 1,
    }
    public enum DevCameraOcclusionMode : long
    {
        Zoom = 0,
        Invisicam = 1,
    }
    public enum DevComputerCameraMovementMode : long
    {
        UserChoice = 0,
        Classic = 1,
        Follow = 2,
        Orbital = 3,
        CameraToggle = 4,
    }
    public enum DevComputerMovementMode : long
    {
        UserChoice = 0,
        KeyboardMouse = 1,
        ClickToMove = 2,
        Scriptable = 3,
    }
    public enum DevTouchCameraMovementMode : long
    {
        UserChoice = 0,
        Classic = 1,
        Follow = 2,
        Orbital = 3,
    }
    public enum DevTouchMovementMode : long
    {
        UserChoice = 0,
        Thumbstick = 1,
        DPad = 2,
        Thumbpad = 3,
        ClickToMove = 4,
        Scriptable = 5,
        DynamicThumbstick = 6,
    }
    public enum DeveloperMemoryTag : long
    {
        Internal = 0,
        HttpCache = 1,
        Instances = 2,
        Signals = 3,
        LuaHeap = 4,
        Script = 5,
        PhysicsCollision = 6,
        BaseParts = 7,
        GraphicsSolidModels = 8,
        GraphicsMeshParts = 10,
        GraphicsParticles = 11,
        GraphicsParts = 12,
        GraphicsSpatialHash = 13,
        GraphicsTerrain = 14,
        GraphicsTexture = 15,
        GraphicsTextureCharacter = 16,
        Sounds = 17,
        StreamingSounds = 18,
        TerrainVoxels = 19,
        Gui = 21,
        Animation = 22,
        Navigation = 23,
        GeometryCSG = 24,
        GraphicsSlimModels = 25,
    }
    public enum DeviceFeatureType : long
    {
        DeviceCapture = 0,
        InExperienceFAE = 1,
    }
    public enum DeviceForm : long
    {
        Console = 0,
        Phone = 1,
        Tablet = 2,
        Desktop = 3,
        VR = 4,
    }
    public enum DeviceLevel : long
    {
        Low = 0,
        Medium = 1,
        High = 2,
    }
    public enum DeviceType : long
    {
        Unknown = 0,
        Desktop = 1,
        Tablet = 2,
        Phone = 3,
    }
    public enum DialogBehaviorType : long
    {
        SinglePlayer = 0,
        MultiplePlayers = 1,
    }
    public enum DialogPurpose : long
    {
        Quest = 0,
        Help = 1,
        Shop = 2,
    }
    public enum DialogTone : long
    {
        Neutral = 0,
        Friendly = 1,
        Enemy = 2,
    }
    public enum Dimension : long
    {
        D3 = 1,
        D2 = 2,
    }
    public enum DisplaySize : long
    {
        Small = 0,
        Medium = 1,
        Large = 2,
    }
    public enum DominantAxis : long
    {
        Width = 0,
        Height = 1,
    }
    public enum DraftStatusCode : long
    {
        OK = 0,
        DraftOutdated = 1,
        ScriptRemoved = 2,
        DraftCommitted = 3,
    }
    public enum DragDetectorDragStyle : long
    {
        TranslateLine = 0,
        TranslatePlane = 1,
        TranslatePlaneOrLine = 2,
        TranslateLineOrPlane = 3,
        TranslateViewPlane = 4,
        RotateAxis = 5,
        RotateTrackball = 6,
        Scriptable = 7,
        BestForDevice = 8,
    }
    public enum DragDetectorPermissionPolicy : long
    {
        Nobody = 0,
        Everybody = 1,
        Scriptable = 2,
    }
    public enum DragDetectorResponseStyle : long
    {
        Geometric = 0,
        Physical = 1,
        Custom = 2,
    }
    public enum DraggerCoordinateSpace : long
    {
        Object = 0,
        World = 1,
    }
    public enum DraggerMovementMode : long
    {
        Geometric = 0,
        Physical = 1,
    }
    public enum DraggingScrollBar : long
    {
        None = 0,
        Horizontal = 1,
        Vertical = 2,
    }
    public enum EasingDirection : long
    {
        In = 0,
        Out = 1,
        InOut = 2,
    }
    public enum EasingStyle : long
    {
        Linear = 0,
        Sine = 1,
        Back = 2,
        Quad = 3,
        Quart = 4,
        Quint = 5,
        Bounce = 6,
        Elastic = 7,
        Exponential = 8,
        Circular = 9,
        Cubic = 10,
    }
    public enum EditableStatus : long
    {
        Unknown = 0,
        Allowed = 1,
        Disallowed = 2,
    }
    public enum ElasticBehavior : long
    {
        WhenScrollable = 0,
        Always = 1,
        Never = 2,
    }
    public enum ExperienceAuthScope : long
    {
        DefaultScope = 0,
        CreatorAssetsCreate = 1,
    }
    public enum ExperienceEventStatus : long
    {
        Active = 0,
        Cancelled = 1,
        Moderated = 2,
        Unpublished = 3,
        Unknown = 4,
    }
    public enum ExperienceStateCaptureSelectionMode : long
    {
        Default = 0,
        SafetyHighlightMode = 1,
    }
    public enum ExperienceStateRecordingLoadMode : long
    {
        NewReplay = 0,
        ContiguousSlice = 1,
        NoncontiguousSlice = 2,
    }
    public enum ExperienceStateRecordingLoadSourceType : long
    {
        S3Url = 0,
        File = 1,
    }
    public enum ExperienceStateRecordingPlaybackMode : long
    {
        Undefined = 0,
        Stopped = 1,
        Playing = 2,
        Rewinding = 3,
    }
    public enum ExplosionType : long
    {
        NoCraters = 0,
        Craters = 1,
    }
    public enum FACSDataLod : long
    {
        LOD0 = 0,
        LOD1 = 1,
        LODCount = 2,
    }
    public enum Face : long
    {
        Top = 0,
        Bottom = 1,
        Left = 2,
        Right = 3,
        Front = 4,
        Back = 5,
    }
    public enum FacialAgeEstimationResultType : long
    {
        Complete = 0,
        Cancel = 1,
        Error = 2,
    }
    public enum FacialAnimationStreamingState : long
    {
        None = 0,
        Audio = 1,
        Video = 2,
        Place = 4,
        Server = 8,
    }
    public enum FacsActionUnit : long
    {
        ChinRaiserUpperLip = 0,
        ChinRaiser = 1,
        FlatPucker = 2,
        Funneler = 3,
        LowerLipSuck = 4,
        LipPresser = 5,
        LipsTogether = 6,
        MouthLeft = 7,
        MouthRight = 8,
        Pucker = 9,
        UpperLipSuck = 10,
        LeftCheekPuff = 11,
        LeftDimpler = 12,
        LeftLipCornerDown = 13,
        LeftLowerLipDepressor = 14,
        LeftLipCornerPuller = 15,
        LeftLipStretcher = 16,
        LeftUpperLipRaiser = 17,
        RightCheekPuff = 18,
        RightDimpler = 19,
        RightLipCornerDown = 20,
        RightLowerLipDepressor = 21,
        RightLipCornerPuller = 22,
        RightLipStretcher = 23,
        RightUpperLipRaiser = 24,
        JawDrop = 25,
        JawLeft = 26,
        JawRight = 27,
        Corrugator = 28,
        LeftBrowLowerer = 29,
        LeftOuterBrowRaiser = 30,
        LeftNoseWrinkler = 31,
        LeftInnerBrowRaiser = 32,
        RightBrowLowerer = 33,
        RightOuterBrowRaiser = 34,
        RightInnerBrowRaiser = 35,
        RightNoseWrinkler = 36,
        EyesLookDown = 37,
        EyesLookLeft = 38,
        EyesLookUp = 39,
        EyesLookRight = 40,
        LeftCheekRaiser = 41,
        LeftEyeUpperLidRaiser = 42,
        LeftEyeClosed = 43,
        RightCheekRaiser = 44,
        RightEyeUpperLidRaiser = 45,
        RightEyeClosed = 46,
        TongueDown = 47,
        TongueOut = 48,
        TongueUp = 49,
    }
    public enum FeatureRestrictionAbuseVector : long
    {
        ExperienceChat = 0,
        Communication = 1,
    }
    public enum FieldOfViewMode : long
    {
        Vertical = 0,
        Diagonal = 1,
        MaxAxis = 2,
    }
    public enum FillDirection : long
    {
        Horizontal = 0,
        Vertical = 1,
    }
    public enum FilterErrorType : long
    {
        BackslashNotEscapingAnything = 0,
        BadBespokeFilter = 1,
        BadName = 2,
        IncompleteOr = 3,
        IncompleteParenthesis = 4,
        InvalidDoubleStar = 5,
        InvalidTilde = 6,
        PropertyBadOperator = 7,
        PropertyDoesNotExist = 8,
        PropertyInvalidField = 9,
        PropertyInvalidValue = 10,
        PropertyUnsupportedFields = 11,
        PropertyUnsupportedProperty = 12,
        UnexpectedNameIndex = 13,
        UnexpectedToken = 14,
        UnfinishedBinaryOperator = 15,
        UnfinishedQuote = 16,
        UnknownBespokeFilter = 17,
        WildcardInProperty = 18,
    }
    public enum FilterResult : long
    {
        Accepted = 0,
        Rejected = 1,
    }
    public enum FilterType : long
    {
        Exclude = 0,
        Include = 1,
    }
    public enum FinishRecordingOperation : long
    {
        Cancel = 0,
        Commit = 1,
        Append = 2,
    }
    public enum FluidFidelity : long
    {
        Automatic = 0,
        UseCollisionGeometry = 1,
        UsePreciseGeometry = 2,
    }
    public enum FluidForces : long
    {
        Default = 0,
        Experimental = 1,
    }
    public enum Font : long
    {
        Legacy = 0,
        Arial = 1,
        ArialBold = 2,
        SourceSans = 3,
        SourceSansBold = 4,
        SourceSansLight = 5,
        SourceSansItalic = 6,
        Bodoni = 7,
        Garamond = 8,
        Cartoon = 9,
        Code = 10,
        Highway = 11,
        SciFi = 12,
        Arcade = 13,
        Fantasy = 14,
        Antique = 15,
        SourceSansSemibold = 16,
        Gotham = 17,
        GothamMedium = 18,
        GothamBold = 19,
        GothamBlack = 20,
        AmaticSC = 21,
        Bangers = 22,
        Creepster = 23,
        DenkOne = 24,
        Fondamento = 25,
        FredokaOne = 26,
        GrenzeGotisch = 27,
        IndieFlower = 28,
        JosefinSans = 29,
        Jura = 30,
        Kalam = 31,
        LuckiestGuy = 32,
        Merriweather = 33,
        Michroma = 34,
        Nunito = 35,
        Oswald = 36,
        PatrickHand = 37,
        PermanentMarker = 38,
        Roboto = 39,
        RobotoCondensed = 40,
        RobotoMono = 41,
        Sarpanch = 42,
        SpecialElite = 43,
        TitilliumWeb = 44,
        Ubuntu = 45,
        Arimo = 50,
        ArimoBold = 51,
        BuilderSans = 52,
        NotoSans = 53,
        NotoSansBold = 54,
        NotoSansItalic = 55,
        NotoSerif = 56,
        NotoSerifBold = 57,
        NotoSerifItalic = 58,
        NotoMono = 59,
        NotoMonoBold = 60,
        NotoSansMono = 61,
        NotoSansMonoBold = 62,
        NotoSansDisplay = 63,
        NotoSansDisplayBold = 64,
        NotoSerifDisplay = 65,
        NotoSerifDisplayBold = 66,
        NotoSansSC = 67,
        NotoSansSCBold = 68,
        NotoSerifSC = 69,
        NotoSerifSCBold = 70,
        FredokaOneBold = 71,
        Montserrat = 72,
        MontserratBold = 73,
        MontserratSemibold = 74,
        GrenzeGotischBold = 75,
        OpenSans = 76,
        OpenSansBold = 77,
        OpenSansItalic = 78,
        OpenSansSemibold = 79,
        ArialBoldItalic = 80,
        SourceCodePro = 81,
        SourceCodeProBold = 82,
        SourceCodeProItalic = 83,
        SourceCodeProSemibold = 84,
        JetBrainsMono = 85,
        Gibson = 86,
        Honkai = 87,
        SegoeUI = 88,
        AppleSystem = 89,
        AmazonEmber = 90,
        Futura = 91,
    }
    public enum FontSize : long
    {
        Size8 = 0,
        Size9 = 1,
        Size10 = 2,
        Size11 = 3,
        Size12 = 4,
        Size14 = 5,
        Size18 = 6,
        Size24 = 7,
        Size36 = 8,
        Size48 = 9,
        Size28 = 10,
        Size32 = 11,
        Size42 = 12,
        Size60 = 13,
        Size96 = 14,
    }
    public enum FontStyle : long
    {
        Normal = 0,
        Italic = 1,
    }
    public enum FontWeight : long
    {
        Thin = 100,
        ExtraLight = 200,
        Light = 300,
        Regular = 400,
        Medium = 500,
        SemiBold = 600,
        Bold = 700,
        ExtraBold = 800,
        Heavy = 900,
    }
    public enum ForceLimitMode : long
    {
        Magnitude = 0,
        PerAxis = 1,
    }
    public enum ForceMode2D : long
    {
        Force = 0,
        Impulse = 1,
    }
    public enum FormFactor : long
    {
        Symmetric = 0,
        Brick = 1,
        Plate = 2,
        Custom = 3,
    }
    public enum FrameStyle : long
    {
        Custom = 0,
        ChatBlue = 1,
        ChatGreen = 4,
        ChatRed = 5,
        DropShadow = 6,
    }
    public enum FramerateManagerMode : long
    {
        Automatic = 0,
        On = 1,
        Off = 2,
    }
    public enum FriendRequestEvent : long
    {
        Issue = 0,
        Revoke = 1,
        Accept = 2,
        Deny = 3,
    }
    public enum FriendStatus : long
    {
        Unknown = 0,
        NotFriend = 1,
        Friend = 2,
        FriendRequestSent = 3,
        FriendRequestReceived = 4,
    }
    public enum FunctionalTestResult : long
    {
        Passed = 0,
        Warning = 1,
        Error = 2,
    }
    public enum GameAvatarType : long
    {
        PlayerChoice = 2,
        R15 = 1,
        R6 = 0,
    }
    public enum GameContext : long
    {
        Game = 1,
        Editor = 2,
        Home = 3,
    }
    public enum GamepadAxis : long
    {
        LeftX = 0,
        LeftY = 1,
        RightX = 2,
        RightY = 3,
        LeftTrigger = 4,
        RightTrigger = 5,
    }
    public enum GamepadType : long
    {
        Unknown = 0,
        PS4 = 1,
        PS5 = 2,
        XboxOne = 3,
    }
    public enum GearGenreSetting : long
    {
        AllGenres = 0,
        MatchingGenreOnly = 1,
    }
    public enum GearType : long
    {
        MeleeWeapons = 0,
        RangedWeapons = 1,
        Explosives = 2,
        PowerUps = 3,
        NavigationEnhancers = 4,
        MusicalInstruments = 5,
        SocialItems = 6,
        BuildingTools = 7,
        Transport = 8,
    }
    public enum Genre : long
    {
        All = 0,
        TownAndCity = 1,
        Fantasy = 2,
        SciFi = 3,
        Ninja = 4,
        Scary = 5,
        Pirate = 6,
        Adventure = 7,
        Sports = 8,
        Funny = 9,
        WildWest = 10,
        War = 11,
        SkatePark = 12,
        Tutorial = 13,
    }
    public enum GradientTileMode : long
    {
        Clamp = 0,
        Mirror = 2,
        Repeat = 1,
    }
    public enum GradientType : long
    {
        Conical = 2,
        Elliptical = 3,
        Linear = 0,
        Radial = 1,
    }
    public enum GraphicsLevel : long
    {
        Automatic = 0,
        Compatibility = 1,
        Performance = 2,
        Low = 3,
        Medium = 4,
        High = 5,
        Ultra = 6,
    }
    public enum GraphicsMode : long
    {
        Automatic = 1,
        Direct3D11 = 2,
        OpenGL = 4,
        Metal = 5,
        Vulkan = 6,
        NoGraphics = 9,
    }
    public enum GraphicsOptimizationMode : long
    {
        Performance = 0,
        Balanced = 1,
        Quality = 2,
    }
    public enum GroupMembershipStatus : long
    {
        None = 0,
        Joined = 1,
        JoinRequestPending = 2,
        AlreadyMember = 3,
    }
    public enum GuiState : long
    {
        Idle = 0,
        Hover = 1,
        Press = 2,
        NonInteractable = 3,
    }
    public enum GuiType : long
    {
        Core = 0,
        Custom = 1,
        PlayerNameplates = 2,
        CustomBillboards = 3,
        CoreBillboards = 4,
    }
    public enum HandRigDescriptionSide : long
    {
        None = 0,
        Left = 1,
        Right = 2,
    }
    public enum HandlesStyle : long
    {
        Resize = 0,
        Movement = 1,
        Rotation = 2,
    }
    public enum HapticEffectType : long
    {
        Custom = 0,
        UIHover = 1,
        UIClick = 2,
        UINotification = 3,
        GameplayExplosion = 4,
        GameplayCollision = 5,
    }
    public enum HashAlgorithm : long
    {
        Blake2b = 0,
        Blake3 = 1,
        Md5 = 2,
        Sha1 = 3,
        Sha256 = 4,
    }
    public enum HighlightDepthMode : long
    {
        AlwaysOnTop = 0,
        Occluded = 1,
    }
    public enum HorizontalAlignment : long
    {
        Center = 0,
        Left = 1,
        Right = 2,
    }
    public enum HoverAnimateSpeed : long
    {
        VerySlow = 0,
        Slow = 1,
        Medium = 2,
        Fast = 3,
        VeryFast = 4,
    }
    public enum HttpCachePolicy : long
    {
        None = 0,
        Full = 1,
        DataOnly = 2,
        Default = 3,
        InternalRedirectRefresh = 4,
    }
    public enum HttpCompression : long
    {
        None = 0,
        Gzip = 1,
    }
    public enum HttpContentType : long
    {
        ApplicationJson = 0,
        ApplicationXml = 1,
        ApplicationUrlEncoded = 2,
        TextPlain = 3,
        TextXml = 4,
    }
    public enum HttpError : long
    {
        OK = 0,
        InvalidUrl = 1,
        DnsResolve = 2,
        ConnectFail = 3,
        OutOfMemory = 4,
        TimedOut = 5,
        TooManyRedirects = 6,
        InvalidRedirect = 7,
        NetFail = 8,
        Aborted = 9,
        SslConnectFail = 10,
        SslVerificationFail = 11,
        Unknown = 12,
        ConnectionClosed = 13,
        ServerProtocolError = 14,
        CreatorEnvironmentsNotSupportedByService = 15,
    }
    public enum HttpRequestType : long
    {
        Default = 0,
        MarketplaceService = 2,
        Players = 7,
        Chat = 15,
        Avatar = 16,
        Analytics = 23,
        Localization = 25,
    }
    public enum HumanoidCollisionType : long
    {
        OuterBox = 0,
        InnerBox = 1,
    }
    public enum HumanoidDisplayDistanceType : long
    {
        Viewer = 0,
        Subject = 1,
        None = 2,
    }
    public enum HumanoidHealthDisplayType : long
    {
        DisplayWhenDamaged = 0,
        AlwaysOn = 1,
        AlwaysOff = 2,
    }
    public enum HumanoidRigType : long
    {
        R6 = 0,
        R15 = 1,
    }
    public enum HumanoidStateType : long
    {
        FallingDown = 0,
        Ragdoll = 1,
        GettingUp = 2,
        Jumping = 3,
        Swimming = 4,
        Freefall = 5,
        Flying = 6,
        Landed = 7,
        Running = 8,
        RunningNoPhysics = 10,
        StrafingNoPhysics = 11,
        Climbing = 12,
        Seated = 13,
        PlatformStanding = 14,
        Dead = 15,
        Physics = 16,
        None = 18,
    }
    public enum IKCollisionsMode : long
    {
        NoCollisions = 0,
        OtherMechanismsAnchored = 1,
        IncludeContactedMechanisms = 2,
    }
    public enum IKControlConstraintSupport : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum IKControlType : long
    {
        Transform = 0,
        Position = 1,
        Rotation = 2,
        LookAt = 3,
    }
    public enum IXPLoadingStatus : long
    {
        None = 0,
        Pending = 1,
        Initialized = 2,
        ErrorInvalidUser = 3,
        ErrorConnection = 4,
        ErrorJsonParse = 5,
        ErrorTimedOut = 6,
    }
    public enum ImageAlphaType : long
    {
        Default = 1,
        LockCanvasAlpha = 2,
        LockCanvasColor = 3,
    }
    public enum ImageCombineType : long
    {
        BlendSourceOver = 1,
        Overwrite = 2,
        Add = 3,
        Multiply = 4,
        AlphaBlend = 5,
    }
    public enum InOut : long
    {
        Edge = 0,
        Inset = 1,
        Center = 2,
    }
    public enum InfoType : long
    {
        Asset = 0,
        Product = 1,
        GamePass = 2,
        Subscription = 3,
        Bundle = 4,
    }
    public enum InitialDockState : long
    {
        Top = 0,
        Bottom = 1,
        Left = 2,
        Right = 3,
        Float = 4,
    }
    public enum InputActionType : long
    {
        Bool = 0,
        Direction1D = 1,
        Direction2D = 2,
        Direction3D = 3,
        ViewportPosition = 4,
    }
    public enum InputSink : long
    {
        Activate = 1,
        All = 100,
        None = 0,
    }
    public enum InputType : long
    {
        NoInput = 0,
        Constant = 12,
        Sin = 13,
    }
    public enum IntermediateMeshGenerationResult : long
    {
        HighQualityMesh = 0,
    }
    public enum InterpolationThrottlingMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum InviteState : long
    {
        Placed = 0,
        Accepted = 1,
        Declined = 2,
        Missed = 3,
    }
    public enum ItemLineAlignment : long
    {
        Automatic = 0,
        Start = 1,
        Center = 2,
        End = 3,
        Stretch = 4,
    }
    public enum JoinSource : long
    {
        CreatedItemAttribution = 1,
    }
    public enum JointCreationMode : long
    {
        All = 0,
        Surface = 1,
        None = 2,
    }
    public enum JointType2D : long
    {
        Revolute = 0,
        Prismatic = 1,
        Distance = 2,
        Pulley = 3,
        Mouse = 4,
        Gear = 5,
        Wheel = 6,
        Weld = 7,
        Friction = 8,
        Motor = 9,
    }
    public enum KeyCode : long
    {
        None = 0,
        Space = 32,
        Quote = 39,
        Comma = 44,
        Minus = 45,
        Period = 46,
        Slash = 47,
        Zero = 48,
        One = 49,
        Two = 50,
        Three = 51,
        Four = 52,
        Five = 53,
        Six = 54,
        Seven = 55,
        Eight = 56,
        Nine = 57,
        Semicolon = 59,
        Equals = 61,
        A = 65,
        B = 66,
        C = 67,
        D = 68,
        E = 69,
        F = 70,
        G = 71,
        H = 72,
        I = 73,
        J = 74,
        K = 75,
        L = 76,
        M = 77,
        N = 78,
        O = 79,
        P = 80,
        Q = 81,
        R = 82,
        S = 83,
        T = 84,
        U = 85,
        V = 86,
        W = 87,
        X = 88,
        Y = 89,
        Z = 90,
        LeftBracket = 91,
        Backslash = 92,
        RightBracket = 93,
        Grave = 96,
        Escape = 256,
        Return = 257,
        Tab = 258,
        Backspace = 259,
        Insert = 260,
        Delete = 261,
        Right = 262,
        Left = 263,
        Down = 264,
        Up = 265,
        PageUp = 266,
        PageDown = 267,
        Home = 268,
        End = 269,
        CapsLock = 280,
        ScrollLock = 281,
        NumLock = 282,
        PrintScreen = 283,
        Pause = 284,
        F1 = 290,
        F2 = 291,
        F3 = 292,
        F4 = 293,
        F5 = 294,
        F6 = 295,
        F7 = 296,
        F8 = 297,
        F9 = 298,
        F10 = 299,
        F11 = 300,
        F12 = 301,
        ZeroPad = 320,
        OnePad = 321,
        TwoPad = 322,
        ThreePad = 323,
        FourPad = 324,
        FivePad = 325,
        SixPad = 326,
        SevenPad = 327,
        EightPad = 328,
        NinePad = 329,
        Decimal = 330,
        Divide = 331,
        Multiply = 332,
        Subtract = 333,
        Add = 334,
        KeypadEnter = 335,
        KeypadEquals = 336,
        LeftShift = 340,
        LeftControl = 341,
        LeftAlt = 342,
        LeftSuper = 343,
        RightShift = 344,
        RightControl = 345,
        RightAlt = 346,
        RightSuper = 347,
        Apps = 348,
        ButtonX = 349,
        VolumeUp = 350,
        VolumeDown = 351,
        ButtonSelect = 352,
        ButtonA = 353,
        ButtonB = 354,
        ButtonY = 355,
        ButtonL1 = 356,
        ButtonR1 = 357,
        ButtonL2 = 358,
        ButtonR2 = 359,
        ButtonL3 = 360,
        ButtonR3 = 361,
        ButtonStart = 362,
        DPadUp = 363,
        DPadDown = 364,
        DPadLeft = 365,
        DPadRight = 366,
        Thumbstick1 = 367,
        Thumbstick2 = 368,
    }
    public enum KeyInterpolationMode : long
    {
        Constant = 0,
        Linear = 1,
        Cubic = 2,
    }
    public enum KeywordFilterType : long
    {
        Include = 0,
        Exclude = 1,
    }
    public enum KinemiumBloomMode : long
    {
        Mix = 1,
        Additive = 2,
        Screen = 3,
    }
    public enum KinemiumDownscaleMode : long
    {
        Nearest = 1,
        Linear = 2,
        Box = 3,
    }
    public enum KinemiumFogMode : long
    {
        Linear = 1,
        Exponential = 2,
        Exponential2 = 3,
    }
    public enum KinemiumGraphicsPreset : long
    {
        Off = 0,
        Low = 1,
        Medium = 2,
        High = 3,
    }
    public enum KinemiumMouseCursor : long
    {
        MOUSE_CURSOR_DEFAULT = 0,
        MOUSE_CURSOR_ARROW = 1,
        MOUSE_CURSOR_IBEAM = 2,
        MOUSE_CURSOR_CROSSHAIR = 3,
        MOUSE_CURSOR_POINTING_HAND = 4,
        MOUSE_CURSOR_RESIZE_EW = 5,
        MOUSE_CURSOR_RESIZE_NS = 6,
        MOUSE_CURSOR_RESIZE_NWSE = 7,
        MOUSE_CURSOR_RESIZE_NESW = 8,
        MOUSE_CURSOR_RESIZE_ALL = 9,
        MOUSE_CURSOR_NOT_ALLOWED = 10,
    }
    public enum KinemiumOutputMode : long
    {
        Scene = 1,
        Albedo = 2,
        Normal = 3,
        ORM = 4,
        Diffuse = 5,
        Specular = 6,
        SSAO = 7,
        SSIL = 8,
        SSGI = 9,
        SSR = 10,
        Bloom = 11,
        DOF = 12,
    }
    public enum KinemiumTonemapMode : long
    {
        ACES = 1,
        Reinhard = 2,
        Filmic = 3,
        Hejl = 4,
        ACESFilmic = 5,
    }
    public enum KinemiumUpscaleMode : long
    {
        Nearest = 1,
        Linear = 2,
        Bicubic = 3,
        Lanczos = 4,
    }
    public enum Language : long
    {
        Default = 0,
    }
    public enum LeftRight : long
    {
        Left = 0,
        Center = 1,
        Right = 2,
    }
    public enum LexemeType : long
    {
        Eof = 0,
        Name = 1,
        QuotedString = 2,
        Number = 3,
        And = 4,
        Or = 5,
        Equal = 6,
        TildeEqual = 7,
        GreaterThan = 8,
        GreaterThanEqual = 9,
        LessThan = 10,
        LessThanEqual = 11,
        Colon = 12,
        Dot = 13,
        LeftParenthesis = 14,
        RightParenthesis = 15,
        Star = 16,
        DoubleStar = 17,
        ReservedSpecial = 18,
    }
    public enum LightAttenuationMode : long
    {
        Legacy = 0,
        Realistic = 1,
    }
    public enum LightingStyle : long
    {
        Realistic = 0,
        Soft = 1,
    }
    public enum Limb : long
    {
        Head = 0,
        Torso = 1,
        LeftArm = 2,
        RightArm = 3,
        LeftLeg = 4,
        RightLeg = 5,
        Unknown = 6,
    }
    public enum LineJoinMode : long
    {
        Round = 0,
        Bevel = 1,
        Miter = 2,
    }
    public enum ListDisplayMode : long
    {
        Horizontal = 0,
        Vertical = 1,
    }
    public enum ListenerLocation : long
    {
        Default = 0,
        None = 1,
        Character = 2,
        Camera = 3,
    }
    public enum ListenerType : long
    {
        Camera = 0,
        CFrame = 1,
        ObjectPosition = 2,
        ObjectCFrame = 3,
    }
    public enum LiveEditingAtomicUpdateResponse : long
    {
        Success = 0,
        FailureGuidNotFound = 1,
        FailureHashMismatch = 2,
        FailureOperationIllegal = 3,
    }
    public enum LiveEditingBroadcastMessageType : long
    {
        Normal = 0,
        Warning = 1,
        Error = 2,
    }
    public enum LoadCharacterLayeredClothing : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum LoadDynamicHeads : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum LocationType : long
    {
        Character = 0,
        Camera = 1,
        ObjectPosition = 2,
    }
    public enum LuauTypeCheckMode : long
    {
        Default = 0,
        NoCheck = 1,
        Nonstrict = 2,
        Strict = 3,
    }
    public enum MachineNetworkOwner : long
    {
        Server = 0,
        Client = 1,
    }
    public enum MakeupType : long
    {
        Face = 0,
        Lip = 1,
        Eye = 2,
    }
    public enum MarketplaceBulkPurchasePromptStatus : long
    {
        Completed = 1,
        Aborted = 2,
        Error = 3,
    }
    public enum MarketplaceProductType : long
    {
        AvatarAsset = 1,
        AvatarBundle = 2,
    }
    public enum MarkupKind : long
    {
        PlainText = 0,
        Markdown = 1,
    }
    public enum MatchmakingType : long
    {
        Default = 1,
        XboxOnly = 2,
        PlayStationOnly = 3,
    }
    public enum Material : long
    {
        SmoothPlastic = 0,
        Wood = 1,
        Brick = 2,
        Grass = 3,
        Concrete = 4,
        Slate = 5,
        Glass = 6,
        Neon = 7,
        Sand = 8,
        Water = 9,
        debug = 10,
        Air = 11,
        Plastic = 12,
        WoodPlanks = 13,
        Marble = 14,
        Basalt = 15,
        CrackedLava = 16,
        Limestone = 17,
        Granite = 18,
        Pavement = 19,
        Pebble = 20,
        Cobblestone = 21,
        Rock = 22,
        Sandstone = 23,
        CorrodedMetal = 24,
        DiamondPlate = 25,
        Foil = 26,
        Metal = 27,
        LeafyGrass = 28,
        Fabric = 29,
        Snow = 30,
        Mud = 31,
        Ground = 32,
        Asphalt = 33,
        Salt = 34,
        Ice = 35,
        Glacier = 36,
        ForceField = 37,
        Cardboard = 38,
        Carpet = 39,
        CeramicTiles = 40,
        ClayRoofTiles = 41,
        RoofShingles = 42,
        Leather = 43,
        Plaster = 44,
        Rubber = 45,
    }
    public enum MaterialPattern : long
    {
        Regular = 0,
        Organic = 1,
    }
    public enum MaterialShading : long
    {
        Standard = 0,
        Hair = 1,
        Eye = 2,
    }
    public enum MembershipType : long
    {
        None = 0,
        BuildersClub = 1,
        TurboBuildersClub = 2,
        OutrageousBuildersClub = 3,
        Premium = 4,
    }
    public enum MeshAttribute : long
    {
        Vertex = 0,
        Normal = 1,
        Color = 2,
        UV = 3,
        Face = 4,
    }
    public enum MeshPartDetailLevel : long
    {
        DistanceBased = 0,
        Level00 = 1,
        Level01 = 2,
        Level02 = 3,
        Level03 = 4,
        Level04 = 5,
    }
    public enum MeshPartHeadsAndAccessories : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum MeshScaleUnit : long
    {
        Stud = 0,
        Meter = 1,
        CM = 2,
        MM = 3,
        Foot = 4,
        Inch = 5,
    }
    public enum MeshType : long
    {
        Head = 0,
        Torso = 1,
        Wedge = 2,
        Sphere = 3,
        Cylinder = 4,
        FileMesh = 5,
        Brick = 6,
        Prism = 7,
        Pyramid = 8,
        ParallelRamp = 9,
        RightAngleRamp = 10,
        CornerWedge = 11,
    }
    public enum MessageType : long
    {
        MessageOutput = 0,
        MessageInfo = 1,
        MessageWarning = 2,
        MessageError = 3,
    }
    public enum ModelLevelOfDetail : long
    {
        Automatic = 0,
        StreamingMesh = 1,
        Disabled = 2,
        SLIM = 4,
    }
    public enum ModelStreamingBehavior : long
    {
        Default = 0,
        Legacy = 1,
        Improved = 2,
    }
    public enum ModelStreamingMode : long
    {
        Default = 0,
        Atomic = 1,
        Persistent = 2,
        PersistentPerPlayer = 3,
        Nonatomic = 4,
    }
    public enum ModerationResultCategory : long
    {
        ViolationDetected = 0,
        Borderline = 1,
        NoViolationDetected = 2,
    }
    public enum ModerationResultLabel : long
    {
        ChildExploitation = 0,
        SuicideSelfInjuryAndHarmfulBehavior = 1,
        ThreatsBullyingAndHarassment = 2,
        TerrorismAndViolentExtremism = 3,
        DiscriminationSlursAndHateSpeech = 4,
        RealWorldSensitiveEvents = 5,
        ViolentContentAndGore = 6,
        RomanticAndSexualContent = 7,
        IllegalAndRegulatedGoodsAndActivities = 8,
        Profanity = 9,
        Other = 100,
    }
    public enum ModerationStatus : long
    {
        ReviewedApproved = 1,
        ReviewedRejected = 2,
        NotReviewed = 3,
        NotApplicable = 4,
        Invalid = 5,
    }
    public enum ModifierKey : long
    {
        Shift = 0,
        Ctrl = 1,
        Alt = 2,
        Meta = 3,
    }
    public enum MouseBehavior : long
    {
        Default = 0,
        LockCenter = 1,
        LockCurrentPosition = 2,
    }
    public enum MouseButton : long
    {
        Left = 0,
        Right = 1,
        Middle = 2,
    }
    public enum MoveState : long
    {
        Stopped = 0,
        Coasting = 1,
        Pushing = 2,
        Stopping = 3,
        AirFree = 4,
    }
    public enum MoverConstraintRootBehaviorMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum MuteState : long
    {
        Unmuted = 0,
        Muted = 1,
    }
    public enum NameOcclusion : long
    {
        NoOcclusion = 0,
        EnemyOcclusion = 1,
        OccludeAll = 2,
    }
    public enum NegateOperationHiddenHistory : long
    {
        None = 0,
        NegatedUnion = 1,
        NegatedIntersection = 2,
    }
    public enum NetworkOwnership : long
    {
        Server = 0,
        Client = 1,
        ServerPart = 2,
        ClientPart = 3,
        Unknown = 4,
    }
    public enum NetworkReliability : long
    {
        ReliableOrdered = 0,
        ReliableUnordered = 1,
        Unreliable = 2,
        UnreliableSequenced = 3,
    }
    public enum NetworkStatus : long
    {
        Unknown = 0,
        Connected = 1,
        Disconnected = 2,
    }
    public enum NoiseType : long
    {
        SimplexGabor = 0,
    }
    public enum NormalId : long
    {
        Right = 0,
        Top = 1,
        Back = 2,
        Left = 3,
        Bottom = 4,
        Front = 5,
    }
    public enum NotificationAnchor : long
    {
        TopRight = 0,
        TopLeft = 1,
        BottomRight = 2,
        BottomLeft = 3,
    }
    public enum NotificationButtonType : long
    {
        Primary = 0,
        Secondary = 1,
    }
    public enum NotificationState : long
    {
        Entering = 0,
        Visible = 1,
        Exiting = 2,
    }
    public enum OperationType : long
    {
        Null = 0,
        Union = 1,
        Subtraction = 2,
        Intersection = 3,
        Primitive = 4,
    }
    public enum OrientationAlignmentMode : long
    {
        OneAttachment = 0,
        TwoAttachment = 1,
    }
    public enum OrthographicMode : long
    {
        Diagonal = 2,
        Horizontal = 1,
        MaxAxis = 3,
        Vertical = 0,
    }
    public enum OutfitSource : long
    {
        All = 1,
        Created = 2,
        Purchased = 3,
    }
    public enum OutfitType : long
    {
        All = 1,
        Avatar = 2,
        DynamicHead = 3,
        Shoes = 4,
    }
    public enum OutputLayoutMode : long
    {
        Horizontal = 0,
        Vertical = 1,
    }
    public enum OverrideMouseIconBehavior : long
    {
        None = 0,
        ForceShow = 1,
        ForceHide = 2,
    }
    public enum PackagePermission : long
    {
        None = 0,
        NoAccess = 1,
        Revoked = 2,
        UseView = 3,
        Edit = 4,
        Own = 5,
    }
    public enum PartType : long
    {
        Ball = 0,
        Block = 1,
        Cylinder = 2,
        Wedge = 3,
        CornerWedge = 4,
        Cone = 5,
        Pyramid = 6,
        Truss = 7,
        Torus = 8,
        TriangleWedge = 9,
        Capsule = 10,
    }
    public enum ParticleBillboardMode : long
    {
        Disabled = 0,
        Front = 1,
        YAxis = 2,
    }
    public enum ParticleBlendMode : long
    {
        Mix = 0,
        Additive = 1,
        Multiply = 2,
        PremultipliedAlpha = 3,
    }
    public enum ParticleCullMode : long
    {
        None = 0,
        Back = 1,
        Front = 2,
    }
    public enum ParticleEmitter2DEmissionMode : long
    {
        Point = 0,
        BoundingBox = 1,
    }
    public enum ParticleEmitterShape : long
    {
        Box = 0,
        Sphere = 1,
        Cylinder = 2,
        Disc = 3,
    }
    public enum ParticleEmitterShapeInOut : long
    {
        Outward = 0,
        Inward = 1,
        InAndOut = 2,
    }
    public enum ParticleEmitterShapeStyle : long
    {
        Volume = 0,
        Surface = 1,
    }
    public enum ParticleFlipbookLayout : long
    {
        None = 0,
        Grid2x2 = 1,
        Grid4x4 = 2,
        Grid8x8 = 3,
        Custom = 4,
    }
    public enum ParticleFlipbookMode : long
    {
        Loop = 0,
        OneShot = 1,
        PingPong = 2,
        Random = 3,
    }
    public enum ParticleFlipbookTextureCompatible : long
    {
        NotCompatible = 0,
        Compatible = 1,
        Unknown = 2,
    }
    public enum ParticleOrientation : long
    {
        FacingCamera = 0,
        FacingCameraWorldUp = 1,
        VelocityParallel = 2,
        VelocityPerpendicular = 3,
    }
    public enum ParticleTransparencyMode : long
    {
        Disabled = 0,
        Prepass = 1,
        Alpha = 2,
    }
    public enum Path3DMode : long
    {
        Linear = 0,
        Bezier = 1,
        CatmullRom = 2,
        Hermite = 3,
    }
    public enum PathStatus : long
    {
        Success = 0,
        NoPath = 5,
        ClosestNoPath = 1,
        ClosestOutOfRange = 2,
        FailStartNotEmpty = 3,
        FailFinishNotEmpty = 4,
    }
    public enum PathWaypointAction : long
    {
        Walk = 0,
        Jump = 1,
        Custom = 2,
    }
    public enum PathfindingUseImprovedSearch : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum PeoplePageLayout : long
    {
        Card = 0,
        List = 1,
    }
    public enum PerformanceOverlayMode : long
    {
        Overdraw = 0,
        Transparent = 1,
        Decals = 2,
        Lights = 3,
    }
    public enum PermissionLevelShown : long
    {
        Game = 0,
        Studio = 3,
    }
    public enum PhysicsEngine : long
    {
        Default = 0,
        Jolt = 1,
        Ode = 2,
        Bullet = 3,
        PhysX = 4,
        Impulse3D = 6,
    }
    public enum PhysicsMaterialCombine : long
    {
        Average = 0,
        Min = 1,
        Multiply = 2,
        Max = 3,
    }
    public enum PhysicsSimulationRate : long
    {
        Fixed240Hz = 0,
        Fixed120Hz = 1,
        Fixed60Hz = 2,
    }
    public enum PhysicsSteppingMethod : long
    {
        Default = 0,
        Fixed = 1,
        Adaptive = 2,
    }
    public enum PlaceContentPreference : long
    {
        None = 0,
        All = 1,
        MentionsAndReplies = 2,
        Unknown = 3,
    }
    public enum PlacePublishType : long
    {
        None = 0,
        Publish = 1,
        Save = 2,
    }
    public enum Platform : long
    {
        Windows = 0,
        OSX = 1,
        IOS = 2,
        Android = 3,
        XBoxOne = 4,
        PS4 = 5,
        PS3 = 6,
        XBox360 = 7,
        WiiU = 8,
        NX = 9,
        Ouya = 10,
        AndroidTV = 11,
        Chromecast = 12,
        Linux = 13,
        SteamOS = 14,
        WebOS = 15,
        DOS = 16,
        BeOS = 17,
        UWP = 18,
        PS5 = 19,
        MetaOS = 20,
        FreeBSD = 21,
        None = 22,
    }
    public enum PlaybackState : long
    {
        Begin = 0,
        Delayed = 1,
        Playing = 2,
        Paused = 3,
        Completed = 4,
        Cancelled = 5,
    }
    public enum PlayerActions : long
    {
        CharacterForward = 0,
        CharacterBackward = 1,
        CharacterLeft = 2,
        CharacterRight = 3,
        CharacterJump = 4,
    }
    public enum PlayerCharacterDestroyBehavior : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum PlayerChatType : long
    {
        All = 0,
        Team = 1,
        Whisper = 2,
    }
    public enum PlayerDataErrorState : long
    {
        LoadFailed = 0,
        FlushFailed = 1,
        ReleaseFailed = 2,
        None = 3,
    }
    public enum PlayerDataLoadFailureBehavior : long
    {
        Failure = 0,
        FallbackToDefault = 1,
        Kick = 2,
    }
    public enum PlayerExitReason : long
    {
        Unknown = 0,
        PlatformKick = 1,
        CreatorKick = 2,
    }
    public enum PluginIntents : long
    {
        Filesystem = 1,
        FFI = 2,
        Sound = 3,
        Graphics = 4,
        UI = 5,
        Input = 6,
        Threading = 7,
        Network = 8,
        Audio = 9,
        Rendering = 10,
        Physics = 11,
        Serialization = 13,
        Debugging = 14,
        CSG = 15,
    }
    public enum PoseEasingDirection : long
    {
        In = 0,
        Out = 1,
        InOut = 2,
    }
    public enum PoseEasingStyle : long
    {
        Linear = 0,
        Constant = 1,
        Elastic = 2,
        Cubic = 3,
        Bounce = 4,
        CubicV2 = 5,
    }
    public enum PositionAlignmentMode : long
    {
        OneAttachment = 0,
        TwoAttachment = 1,
    }
    public enum PredictionMode : long
    {
        Automatic = 0,
        On = 1,
        Off = 2,
    }
    public enum PredictionStatus : long
    {
        Authoritative = 0,
        Predicted = 1,
        None = 2,
    }
    public enum PredictiveStreamingMode : long
    {
        Default = 0,
        Disabled = 2,
        Enabled = 1,
    }
    public enum PreferredInput : long
    {
        KeyboardAndMouse = 0,
        Gamepad = 1,
        Touch = 2,
    }
    public enum PreferredTextSize : long
    {
        Medium = 1,
        Large = 2,
        Larger = 3,
        Largest = 4,
    }
    public enum PrimalPhysicsSolver : long
    {
        Default = 0,
        Experimental = 1,
        Disabled = 2,
    }
    public enum PrimitiveType : long
    {
        Null = 0,
        Ball = 1,
        Cylinder = 2,
        Block = 3,
        Wedge = 4,
        CornerWedge = 5,
    }
    public enum PrivilegeType : long
    {
        Owner = 255,
        Admin = 240,
        Member = 128,
        Visitor = 10,
        Banned = 0,
    }
    public enum ProductLocationRestriction : long
    {
        AvatarShop = 0,
        AllowedGames = 1,
        AllGames = 2,
    }
    public enum ProductPurchaseChannel : long
    {
        InExperience = 1,
        ExperienceDetailsPage = 2,
        AdReward = 3,
        CommerceProduct = 4,
    }
    public enum ProductPurchaseDecision : long
    {
        NotProcessedYet = 0,
        PurchaseGranted = 1,
    }
    public enum ProjectionType : long
    {
        Orthographic = 1,
        Perspective = 0,
    }
    public enum PromptCreateAssetResult : long
    {
        Success = 1,
        PermissionDenied = 2,
        Timeout = 3,
        UploadFailed = 4,
        NoUserInput = 5,
        UnknownFailure = 6,
        UGCValidationFailed = 7,
        ModeratedName = 8,
        PurchaseFailure = 9,
        TokenInvalid = 10,
    }
    public enum PromptCreateAvatarResult : long
    {
        Success = 1,
        PermissionDenied = 2,
        Timeout = 3,
        UploadFailed = 4,
        NoUserInput = 5,
        InvalidHumanoidDescription = 6,
        UGCValidationFailed = 7,
        ModeratedName = 8,
        MaxOutfits = 9,
        PurchaseFailure = 10,
        UnknownFailure = 11,
        TokenInvalid = 12,
    }
    public enum PromptExperienceDetailsResult : long
    {
        PromptClosed = 0,
        TeleportAttempted = 1,
    }
    public enum PromptLinkSharingResult : long
    {
        Success = 1,
        PlayerLeft = 2,
        InvalidLaunchData = 3,
    }
    public enum PromptPublishAssetResult : long
    {
        Success = 1,
        PermissionDenied = 2,
        Timeout = 3,
        UploadFailed = 4,
        NoUserInput = 5,
        UnknownFailure = 6,
    }
    public enum PropertyStatus : long
    {
        Ok = 0,
        Warning = 1,
        Error = 2,
    }
    public enum ProximityPromptExclusivity : long
    {
        OnePerButton = 0,
        OneGlobally = 1,
        AlwaysShow = 2,
    }
    public enum ProximityPromptInputType : long
    {
        Keyboard = 0,
        Gamepad = 1,
        Touch = 2,
    }
    public enum ProximityPromptStyle : long
    {
        Default = 0,
        Custom = 1,
    }
    public enum QualityLevel : long
    {
        Automatic = 0,
        Level01 = 1,
        Level02 = 2,
        Level03 = 3,
        Level04 = 4,
        Level05 = 5,
        Level06 = 6,
        Level07 = 7,
        Level08 = 8,
        Level09 = 9,
        Level10 = 10,
        Level11 = 11,
        Level12 = 12,
        Level13 = 13,
        Level14 = 14,
        Level15 = 15,
        Level16 = 16,
        Level17 = 17,
        Level18 = 18,
        Level19 = 19,
        Level20 = 20,
        Level21 = 21,
    }
    public enum QualityPreset : long
    {
        Custom = 0,
        Low = 1,
        Medium = 2,
        High = 3,
        Ultra = 4,
    }
    public enum R15CollisionType : long
    {
        OuterBox = 0,
        InnerBox = 1,
    }
    public enum RaycastFilterType : long
    {
        Exclude = 0,
        Include = 1,
    }
    public enum RaycastMode2D : long
    {
        Closest = 0,
        Any = 1,
        All = 2,
    }
    public enum ReadCapturesFromGalleryResult : long
    {
        Success = 0,
        NeedPermission = 1,
    }
    public enum RecommendationActionType : long
    {
        AddReaction = 0,
        RemoveReaction = 1,
        Share = 2,
        Report = 3,
        Comment = 4,
        Play = 5,
        Purchase = 6,
    }
    public enum RecommendationDepartureIntent : long
    {
        Neutral = 0,
        Positive = 1,
        Negative = 2,
    }
    public enum RecommendationImpressionType : long
    {
        View = 0,
        NotViewable = 1,
    }
    public enum RecommendationItemContentType : long
    {
        Static = 0,
        Dynamic = 1,
        Interactive = 2,
    }
    public enum RecommendationItemVisibility : long
    {
        Private = 0,
        Public = 1,
    }
    public enum RejectCharacterDeletions : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum RenderFidelity : long
    {
        Automatic = 0,
        Precise = 1,
        Performance = 2,
    }
    public enum RenderPriority : long
    {
        First = 0,
        Input = 100,
        Camera = 200,
        Character = 300,
        Last = 2000,
    }
    public enum RenderingCacheOptimizationMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum RenderingTestComparisonMethod : long
    {
        psnr = 0,
        diff = 1,
    }
    public enum ReplicateInstanceDestroySetting : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum ReplicationMode : long
    {
        Automatic = 0,
        ServerOnly = 1,
        OwnerOnly = 2,
        Manual = 3,
        Never = 4,
    }
    public enum ResampleMode : long
    {
        Default = 0,
        Linear = 1,
        Nearest = 2,
    }
    public enum ResamplerMode : long
    {
        Default = 0,
        Pixelated = 1,
    }
    public enum ReservedHighlightId : long
    {
        Standard = 0,
        Selection = 524288,
        Hover = 262144,
        Active = 131072,
    }
    public enum RestPose : long
    {
        Default = 0,
        RotationsReset = 1,
        Custom = 2,
    }
    public enum RestPoseModel : long
    {
        FromRigInACE = 0,
        FromRigInFile = 1,
    }
    public enum ReturnKeyType : long
    {
        Default = 0,
        Done = 1,
        Go = 2,
        Next = 3,
        Search = 4,
        Send = 5,
    }
    public enum ReverbType : long
    {
        NoReverb = 0,
        GenericReverb = 1,
        PaddedCell = 2,
        Room = 3,
        Bathroom = 4,
        LivingRoom = 5,
        StoneRoom = 6,
        Auditorium = 7,
        ConcertHall = 8,
        Cave = 9,
        Arena = 10,
        Hangar = 11,
        CarpettedHallway = 12,
        Hallway = 13,
        StoneCorridor = 14,
        Alley = 15,
        Forest = 16,
        City = 17,
        Mountains = 18,
        Quarry = 19,
        Plain = 20,
        ParkingLot = 21,
        SewerPipe = 22,
        UnderWater = 23,
    }
    public enum ReviewableContentState : long
    {
        Pending = 0,
        Completed = 1,
        Failed = 2,
    }
    public enum RibbonTool : long
    {
        Select = 0,
        Scale = 1,
        Rotate = 2,
        Move = 3,
        Transform = 4,
        ColorPicker = 5,
        MaterialPicker = 6,
        Group = 7,
        Ungroup = 8,
        None = 9,
        PivotEditor = 10,
    }
    public enum RigLabel : long
    {
        Invalid = 0,
        Root = 1,
        Pelvis = 2,
        Waist = 3,
        Chest = 4,
        Neck = 5,
        HeadBase = 6,
        LeftClavicle = 7,
        LeftShoulder = 8,
        LeftElbow = 9,
        LeftWrist = 10,
        RightClavicle = 11,
        RightShoulder = 12,
        RightElbow = 13,
        RightWrist = 14,
        LeftHip = 15,
        LeftKnee = 16,
        LeftAnkle = 17,
        LeftToes = 18,
        RightHip = 19,
        RightKnee = 20,
        RightAnkle = 21,
        RightToes = 22,
    }
    public enum RigScale : long
    {
        Default = 0,
        Rthro = 1,
        RthroNarrow = 2,
    }
    public enum RigType : long
    {
        R15 = 0,
        CustomHumanoid = 1,
        Custom = 2,
        None = 3,
    }
    public enum RigidbodyConstraints2D : long
    {
        None = 0,
        FreezePositionX = 1,
        FreezePositionY = 2,
        FreezeRotation = 4,
        FreezeAll = 7,
    }
    public enum RollOffMode : long
    {
        Inverse = 0,
        Linear = 1,
        LinearSquare = 2,
        InverseTapered = 3,
    }
    public enum RolloutState : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum RotationOrder : long
    {
        XYZ = 0,
        XZY = 1,
        YZX = 2,
        YXZ = 3,
        ZXY = 4,
        ZYX = 5,
    }
    public enum RotationType : long
    {
        MovementRelative = 0,
        CameraRelative = 1,
    }
    public enum RsvpStatus : long
    {
        None = 0,
        Going = 1,
        NotGoing = 2,
    }
    public enum RtlTextSupport : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum RunContext : long
    {
        Legacy = 0,
        Server = 1,
        Client = 2,
        Plugin = 3,
    }
    public enum RunState : long
    {
        Stopped = 0,
        Running = 1,
        Paused = 2,
    }
    public enum RuntimeUndoBehavior : long
    {
        Aggregate = 0,
        Snapshot = 1,
        Hybrid = 2,
    }
    public enum SafeAreaCompatibility : long
    {
        None = 0,
        FullscreenExtension = 1,
    }
    public enum SalesTypeFilter : long
    {
        All = 1,
        Collectibles = 2,
        Premium = 3,
        TimedOptions = 4,
    }
    public enum SandboxedInstanceMode : long
    {
        Default = 0,
        Experimental = 1,
    }
    public enum SaveAvatarThumbnailCustomizationFailure : long
    {
        BadThumbnailType = 1,
        BadYRotDeg = 2,
        BadFieldOfViewDeg = 3,
        BadDistanceScale = 4,
        Other = 5,
        Throttled = 6,
    }
    public enum SaveFilter : long
    {
        SaveWorld = 0,
        SaveGame = 1,
        SaveAll = 2,
    }
    public enum SavedQualitySetting : long
    {
        Automatic = 0,
        QualityLevel1 = 1,
        QualityLevel2 = 2,
        QualityLevel3 = 3,
        QualityLevel4 = 4,
        QualityLevel5 = 5,
        QualityLevel6 = 6,
        QualityLevel7 = 7,
        QualityLevel8 = 8,
        QualityLevel9 = 9,
        QualityLevel10 = 10,
    }
    public enum ScaleType : long
    {
        Stretch = 0,
        Slice = 1,
        Tile = 2,
        Fit = 3,
        Crop = 4,
    }
    public enum ScopeCheckResult : long
    {
        ConsentAccepted = 0,
        InvalidScopes = 1,
        Timeout = 2,
        NoUserInput = 3,
        BackendError = 4,
        UnexpectedError = 5,
        InvalidArgument = 6,
        ConsentDenied = 7,
    }
    public enum ScreenInsets : long
    {
        None = 0,
        DeviceSafeInsets = 1,
        CoreUISafeInsets = 2,
        TopbarSafeInsets = 3,
    }
    public enum ScreenOrientation : long
    {
        LandscapeLeft = 0,
        LandscapeRight = 1,
        LandscapeSensor = 2,
        Portrait = 3,
        Sensor = 4,
    }
    public enum ScrollBarInset : long
    {
        None = 0,
        ScrollBar = 1,
        Always = 2,
    }
    public enum ScrollingDirection : long
    {
        X = 1,
        Y = 2,
        XY = 4,
    }
    public enum SecurityCapability : long
    {
        RunClientScript = 0,
        RunServerScript = 1,
        AccessOutsideWrite = 2,
        AssetRequire = 3,
        LoadString = 4,
        ScriptGlobals = 5,
        CreateInstances = 6,
        Basic = 7,
        Audio = 8,
        DataStore = 9,
        Network = 10,
        Physics = 11,
        UI = 12,
        CSG = 13,
        Chat = 14,
        Animation = 15,
        Avatar = 16,
        Input = 17,
        Environment = 18,
        RemoteEvent = 19,
        UnreliableRemoteEvent = 73,
        LegacySound = 20,
        Players = 21,
        CapabilityControl = 22,
        Plugin = 23,
        LocalUser = 24,
        WritePlayer = 25,
        KinemiumScript = 26,
        KinemiumEngine = 27,
        Unassigned = 28,
        InternalTest = 29,
        PluginOrOpenCloud = 30,
        Assistant = 31,
        RemoteCommand = 32,
        AssetRead = 33,
        AssetManagement = 34,
        DynamicGeneration = 35,
        PlatformAvatarEditing = 36,
        AssetCreateUpdate = 37,
        Capture = 38,
        SensitiveInput = 39,
        Monetization = 40,
        LoadOwnedAsset = 41,
        Social = 42,
        ServerCommunication = 43,
        Logging = 44,
        PromptExternalPurchase = 45,
        Groups = 46,
        Teleport = 47,
        Consequences = 48,
        Material = 49,
        AvatarBehavior = 50,
        AvatarAppearance = 51,
        LoadUnownedAsset = 52,
    }
    public enum SelectionBehavior : long
    {
        Escape = 0,
        Stop = 1,
    }
    public enum SelectionRenderMode : long
    {
        Outlines = 0,
        BoundingBoxes = 1,
        Both = 2,
    }
    public enum SelfViewPosition : long
    {
        LastPosition = 0,
        TopLeft = 1,
        TopRight = 2,
        BottomLeft = 3,
        BottomRight = 4,
    }
    public enum SensorMode : long
    {
        Floor = 0,
        Ladder = 1,
    }
    public enum SensorUpdateType : long
    {
        OnRead = 0,
        Manual = 1,
    }
    public enum ServerLiveEditingMode : long
    {
        Uninitialized = 0,
        Enabled = 1,
        Disabled = 2,
    }
    public enum ServiceVisibility : long
    {
        Always = 0,
        Off = 1,
        WithChildren = 2,
    }
    public enum Severity : long
    {
        Error = 1,
        Warning = 2,
        Information = 3,
        Hint = 4,
    }
    public enum ShadowType : long
    {
        Auto = 0,
        PCF = 1,
        DPCF = 2,
        VSM = 3,
        PCSS = 4,
    }
    public enum ShapeType2D : long
    {
        Circle = 0,
        Box = 1,
        Polygon = 2,
        Edge = 3,
        Chain = 4,
    }
    public enum ShowAdResult : long
    {
        ShowCompleted = 1,
        AdNotReady = 2,
        AdAlreadyShowing = 3,
        InternalError = 4,
        ShowInterrupted = 5,
        InsufficientMemory = 6,
    }
    public enum SignalBehavior : long
    {
        Default = 0,
        Immediate = 1,
        Deferred = 2,
        AncestryDeferred = 3,
    }
    public enum SingleplayerScriptMode : long
    {
        RunBoth = 0,
        RunServerScripts = 1,
        RunClientScripts = 2,
    }
    public enum SizeConstraint : long
    {
        RelativeXY = 0,
        RelativeXX = 1,
        RelativeYY = 2,
    }
    public enum SolverConvergenceMetricType : long
    {
        IterationBased = 0,
        AlgorithmAgnostic = 1,
    }
    public enum SolverConvergenceVisualizationMode : long
    {
        Disabled = 0,
        PerIsland = 1,
        PerEdge = 2,
    }
    public enum SortDirection : long
    {
        Ascending = 0,
        Descending = 1,
    }
    public enum SortOrder : long
    {
        Name = 0,
        Custom = 1,
        LayoutOrder = 2,
    }
    public enum SpecialKey : long
    {
        Insert = 0,
        Home = 1,
        End = 2,
        PageUp = 3,
        PageDown = 4,
        ChatHotkey = 5,
    }
    public enum StartCorner : long
    {
        TopLeft = 0,
        TopRight = 1,
        BottomLeft = 2,
        BottomRight = 3,
    }
    public enum StateObjectFieldType : long
    {
        Boolean = 0,
        CFrame = 1,
        Color3 = 2,
        Float = 3,
        Instance = 4,
        Random = 5,
        Vector2 = 6,
        Vector3 = 7,
        INVALID = 8,
    }
    public enum Status : long
    {
        Poison = 0,
        Confusion = 1,
    }
    public enum StepFrequency : long
    {
        Hz60 = 0,
        Hz30 = 1,
        Hz15 = 2,
        Hz10 = 3,
        Hz5 = 4,
        Hz1 = 5,
    }
    public enum StreamOutBehavior : long
    {
        Default = 0,
        LowMemory = 1,
        Opportunistic = 2,
    }
    public enum StreamingIntegrityMode : long
    {
        Default = 0,
        Disabled = 1,
        MinimumRadiusPause = 2,
        PauseOutsideLoadedArea = 3,
    }
    public enum StreamingPauseMode : long
    {
        Default = 0,
        Disabled = 1,
        ClientPhysicsPause = 2,
    }
    public enum StrokeSizingMode : long
    {
        FixedSize = 0,
        ScaledSize = 1,
    }
    public enum StudioCloseMode : long
    {
        None = 0,
        CloseStudio = 1,
        CloseDoc = 2,
        LogOut = 3,
    }
    public enum StudioDataModelType : long
    {
        Edit = 0,
        PlayClient = 1,
        PlayServer = 2,
        Standalone = 3,
        None = 4,
    }
    public enum StudioPlaceUpdateFailureReason : long
    {
        Other = 0,
        TeamCreateConflict = 1,
    }
    public enum StudioScriptEditorColorCategories : long
    {
        Default = 0,
        Operator = 1,
        Number = 2,
        String = 3,
        Comment = 4,
        Keyword = 5,
        Builtin = 6,
        Method = 7,
        Property = 8,
        Nil = 9,
        Bool = 10,
        Function = 11,
        Local = 12,
        Self = 13,
        LuauKeyword = 14,
        FunctionName = 15,
        TODO = 16,
        Background = 17,
        SelectionText = 18,
        SelectionBackground = 19,
        FindSelectionBackground = 20,
        MatchingWordBackground = 21,
        Warning = 22,
        Error = 23,
        Info = 24,
        Hint = 25,
        Whitespace = 26,
        ActiveLine = 27,
        DebuggerCurrentLine = 28,
        DebuggerErrorLine = 29,
        Ruler = 30,
        Bracket = 31,
        Type = 32,
        MenuPrimaryText = 33,
        MenuSecondaryText = 34,
        MenuSelectedText = 35,
        MenuBackground = 36,
        MenuSelectedBackground = 37,
        MenuScrollbarBackground = 38,
        MenuScrollbarHandle = 39,
        MenuBorder = 40,
        DocViewCodeBackground = 41,
        AICOOverlayText = 42,
        AICOOverlayButtonBackground = 43,
        AICOOverlayButtonBackgroundHover = 44,
        AICOOverlayButtonBackgroundPressed = 45,
        IndentationRuler = 46,
    }
    public enum StudioScriptEditorColorPresets : long
    {
        Extra1 = 1,
        Extra2 = 2,
        Custom = 3,
    }
    public enum StudioStyleGuideColor : long
    {
        MainBackground = 0,
        Titlebar = 1,
        Dropdown = 2,
        Tooltip = 3,
        Notification = 4,
        ScrollBar = 5,
        ScrollBarBackground = 6,
        TabBar = 7,
        Tab = 8,
        FilterButtonDefault = 9,
        FilterButtonHover = 10,
        FilterButtonChecked = 11,
        FilterButtonAccent = 12,
        FilterButtonBorder = 13,
        FilterButtonBorderAlt = 14,
        RibbonTab = 15,
        RibbonTabTopBar = 16,
        Button = 17,
        MainButton = 18,
        RibbonButton = 19,
        ViewPortBackground = 20,
        InputFieldBackground = 21,
        Item = 22,
        TableItem = 23,
        CategoryItem = 24,
        GameSettingsTableItem = 25,
        GameSettingsTooltip = 26,
        EmulatorBar = 27,
        EmulatorDropDown = 28,
        ColorPickerFrame = 29,
        CurrentMarker = 30,
        Border = 31,
        DropShadow = 32,
        Shadow = 33,
        Light = 34,
        Dark = 35,
        Mid = 36,
        MainText = 37,
        SubText = 38,
        TitlebarText = 39,
        BrightText = 40,
        DimmedText = 41,
        LinkText = 42,
        WarningText = 43,
        ErrorText = 44,
        InfoText = 45,
        SensitiveText = 46,
        ScriptSideWidget = 47,
        ScriptBackground = 48,
        ScriptText = 49,
        ScriptSelectionText = 50,
        ScriptSelectionBackground = 51,
        ScriptFindSelectionBackground = 52,
        ScriptMatchingWordSelectionBackground = 53,
        ScriptOperator = 54,
        ScriptNumber = 55,
        ScriptString = 56,
        ScriptComment = 57,
        ScriptKeyword = 58,
        ScriptBuiltInFunction = 59,
        ScriptWarning = 60,
        ScriptError = 61,
        ScriptInformation = 62,
        ScriptHint = 63,
        ScriptWhitespace = 64,
        ScriptRuler = 65,
        DocViewCodeBackground = 66,
        DebuggerCurrentLine = 67,
        DebuggerErrorLine = 68,
        DiffFilePathText = 69,
        DiffTextHunkInfo = 70,
        DiffTextNoChange = 71,
        DiffTextAddition = 72,
        DiffTextDeletion = 73,
        DiffTextSeparatorBackground = 74,
        DiffTextNoChangeBackground = 75,
        DiffTextAdditionBackground = 76,
        DiffTextDeletionBackground = 77,
        DiffLineNum = 78,
        DiffLineNumSeparatorBackground = 79,
        DiffLineNumNoChangeBackground = 80,
        DiffLineNumAdditionBackground = 81,
        DiffLineNumDeletionBackground = 82,
        DiffFilePathBackground = 83,
        DiffFilePathBorder = 84,
        ChatIncomingBgColor = 85,
        ChatIncomingTextColor = 86,
        ChatOutgoingBgColor = 87,
        ChatOutgoingTextColor = 88,
        ChatModeratedMessageColor = 89,
        Separator = 90,
        ButtonBorder = 91,
        ButtonText = 92,
        InputFieldBorder = 93,
        CheckedFieldBackground = 94,
        CheckedFieldBorder = 95,
        CheckedFieldIndicator = 96,
        HeaderSection = 97,
        Midlight = 98,
        StatusBar = 99,
        DialogButton = 100,
        DialogButtonText = 101,
        DialogButtonBorder = 102,
        DialogMainButton = 103,
        DialogMainButtonText = 104,
        InfoBarWarningBackground = 105,
        InfoBarWarningText = 106,
        ScriptEditorCurrentLine = 107,
        ScriptMethod = 108,
        ScriptProperty = 109,
        ScriptNil = 110,
        ScriptBool = 111,
        ScriptFunction = 112,
        ScriptLocal = 113,
        ScriptSelf = 114,
        ScriptLuauKeyword = 115,
        ScriptFunctionName = 116,
        ScriptTodo = 117,
        ScriptBracket = 118,
        AttributeCog = 119,
        AICOOverlayText = 128,
        AICOOverlayButtonBackground = 129,
        AICOOverlayButtonBackgroundHover = 130,
        AICOOverlayButtonBackgroundPressed = 131,
        OnboardingCover = 132,
        OnboardingHighlight = 133,
        OnboardingShadow = 134,
        BreakpointMarker = 136,
        DiffLineNumHover = 137,
        DiffLineNumSeparatorBackgroundHover = 138,
    }
    public enum StudioStyleGuideModifier : long
    {
        Default = 0,
        Selected = 1,
        Pressed = 2,
        Disabled = 3,
        Hover = 4,
    }
    public enum Style : long
    {
        AlternatingSupports = 0,
        BridgeStyleSupports = 1,
        NoSupports = 2,
    }
    public enum SubscriptionExpirationReason : long
    {
        ProductInactive = 0,
        ProductDeleted = 1,
        SubscriberCancelled = 2,
        SubscriberRefunded = 3,
        Lapsed = 4,
    }
    public enum SubscriptionPaymentStatus : long
    {
        Paid = 0,
        Refunded = 1,
    }
    public enum SubscriptionPeriod : long
    {
        Month = 0,
    }
    public enum SubscriptionState : long
    {
        NeverSubscribed = 0,
        SubscribedWillRenew = 1,
        SubscribedWillNotRenew = 2,
        SubscribedRenewalPaymentPending = 3,
        Expired = 4,
    }
    public enum SurfaceConstraint : long
    {
        None = 0,
        Hinge = 1,
        SteppingMotor = 2,
        Motor = 3,
    }
    public enum SurfaceGuiShape : long
    {
        Flat = 0,
        CurvedHorizontally = 1,
    }
    public enum SurfaceGuiSizingMode : long
    {
        FixedSize = 0,
        PixelsPerStud = 1,
    }
    public enum SurfaceType : long
    {
        Smooth = 0,
        Glue = 1,
        Weld = 2,
        Studs = 3,
        Inlet = 4,
        Universal = 5,
        Hinge = 6,
        Motor = 7,
        SteppingMotor = 8,
        SmoothNoOutlines = 10,
    }
    public enum SwipeDirection : long
    {
        Right = 0,
        Left = 1,
        Up = 2,
        Down = 3,
        None = 4,
    }
    public enum SystemThemeValue : long
    {
        error = 0,
        light = 1,
        dark = 2,
        systemLight = 3,
        systemDark = 4,
    }
    public enum TableMajorAxis : long
    {
        RowMajor = 0,
        ColumnMajor = 1,
    }
    public enum TeamCreateErrorState : long
    {
        PlaceSizeTooLarge = 0,
        PlaceSizeApproachingLimit = 1,
        PlaceUploadFailing = 2,
        NoError = 3,
    }
    public enum Technology : long
    {
        Voxel = 1,
        Compatibility = 2,
        ShadowMap = 3,
        Future = 4,
        Legacy = 0,
        Unified = 5,
    }
    public enum TelemetryBackend : long
    {
        UNSPECIFIED = 0,
        EventIngest = 1,
        Points = 2,
        Teletune = 3,
        EphemeralCounter = 4,
        EphemeralStat = 5,
        Counter = 6,
        Stat = 7,
    }
    public enum TelemetryStandardizedField : long
    {
        AddDatacenterId = 0,
        AddPlaceId = 1,
        AddUniverseId = 2,
        AddPlaceInstanceId = 3,
        AddPlaySessionId = 4,
        AddCurrentContextName = 5,
        AddOsInfo = 6,
        AddArchitectureInfo = 7,
        AddCpuInfo = 8,
        AddMemoryInfo = 9,
        AddSessionInfo = 10,
    }
    public enum TeleportMethod : long
    {
        TeleportToSpawnByName = 0,
        TeleportToPlaceInstance = 1,
        TeleportToPrivateServer = 2,
        TeleportPartyAsync = 3,
        TeleportToVIPServer = 4,
        TeleportToInstanceBack = 5,
        TeleportUnknown = 6,
    }
    public enum TeleportResult : long
    {
        Success = 0,
        Failure = 1,
        GameNotFound = 2,
        GameEnded = 3,
        GameFull = 4,
        Unauthorized = 5,
        Flooded = 6,
        IsTeleporting = 7,
    }
    public enum TeleportState : long
    {
        RequestedFromServer = 0,
        Started = 1,
        WaitingForServer = 2,
        Failed = 3,
        InProgress = 4,
    }
    public enum TeleportType : long
    {
        ToPlace = 0,
        ToInstance = 1,
        ToReservedServer = 2,
        ToVIPServer = 3,
        ToInstanceBack = 4,
    }
    public enum TerrainAcquisitionMethod : long
    {
        None = 0,
        Legacy = 1,
        Template = 2,
        Generate = 3,
        Import = 4,
        Convert = 5,
        EditAddTool = 6,
        EditSeaLevelTool = 7,
        EditReplaceTool = 8,
        RegionFillTool = 9,
        RegionPasteTool = 10,
        Other = 11,
    }
    public enum TerrainFace : long
    {
        Top = 0,
        Side = 1,
        Bottom = 2,
    }
    public enum TextChatMessageStatus : long
    {
        Unknown = 1,
        Success = 2,
        Sending = 3,
        TextFilterFailed = 4,
        Floodchecked = 5,
        InvalidPrivacySettings = 6,
        InvalidTextChannelPermissions = 7,
        MessageTooLong = 8,
        ModerationTimeout = 9,
    }
    public enum TextDirection : long
    {
        Auto = 0,
        LeftToRight = 1,
        RightToLeft = 2,
    }
    public enum TextFilterContext : long
    {
        PublicChat = 1,
        PrivateChat = 2,
    }
    public enum TextInputType : long
    {
        Default = 0,
        NoSuggestions = 1,
        Number = 2,
        Email = 3,
        Phone = 4,
        Password = 5,
        PasswordShown = 6,
        Username = 7,
        OneTimePassword = 8,
    }
    public enum TextTruncate : long
    {
        None = 0,
        AtEnd = 1,
        SplitWord = 2,
    }
    public enum TextXAlignment : long
    {
        Left = 0,
        Right = 1,
        Center = 2,
    }
    public enum TextYAlignment : long
    {
        Top = 0,
        Center = 1,
        Bottom = 2,
    }
    public enum TextureMode : long
    {
        Stretch = 0,
        Wrap = 1,
        Static = 2,
    }
    public enum TextureQueryType : long
    {
        NonHumanoid = 0,
        NonHumanoidOrphaned = 1,
        Humanoid = 2,
        HumanoidOrphaned = 3,
    }
    public enum ThreadPoolConfig : long
    {
        PerCore4 = 104,
        PerCore3 = 103,
        PerCore2 = 102,
        PerCore1 = 101,
        Auto = 0,
        Threads1 = 1,
        Threads2 = 2,
        Threads3 = 3,
        Threads4 = 4,
        Threads8 = 8,
        Threads16 = 16,
    }
    public enum ThrottlingPriority : long
    {
        Extreme = 2,
        ElevatedOnServer = 1,
        Default = 0,
    }
    public enum ThumbnailSize : long
    {
        Size48x48 = 0,
        Size180x180 = 1,
        Size420x420 = 2,
        Size60x60 = 3,
        Size100x100 = 4,
        Size150x150 = 5,
        Size352x352 = 6,
    }
    public enum ThumbnailType : long
    {
        HeadShot = 0,
        AvatarBust = 1,
        AvatarThumbnail = 2,
    }
    public enum TickCountSampleMethod : long
    {
        Fast = 0,
        Benchmark = 1,
        Precise = 2,
    }
    public enum TonemapperPreset : long
    {
        Default = 0,
        Retro = 1,
    }
    public enum TopBottom : long
    {
        Top = 0,
        Center = 1,
        Bottom = 2,
    }
    public enum TouchCameraMovementMode : long
    {
        Default = 0,
        Classic = 1,
        Follow = 2,
        Orbital = 3,
    }
    public enum TouchMovementMode : long
    {
        Default = 0,
        Thumbstick = 1,
        DPad = 2,
        Thumbpad = 3,
        ClickToMove = 4,
        DynamicThumbstick = 5,
    }
    public enum TrackerError : long
    {
        Ok = 0,
        NoService = 1,
        InitFailed = 2,
        NoVideo = 3,
        VideoError = 4,
        VideoNoPermission = 5,
        VideoUnsupported = 6,
        NoAudio = 7,
        AudioError = 8,
        AudioNoPermission = 9,
        UnsupportedDevice = 10,
    }
    public enum TrackerExtrapolationFlagMode : long
    {
        Auto = 3,
        ForceDisabled = 0,
        ExtrapolateFacsAndPose = 1,
        ExtrapolateFacsOnly = 2,
    }
    public enum TrackerFaceTrackingStatus : long
    {
        FaceTrackingSuccess = 0,
        FaceTrackingNoFaceFound = 1,
        FaceTrackingUnknown = 2,
        FaceTrackingLost = 3,
        FaceTrackingHasTrackingError = 4,
        FaceTrackingIsOccluded = 5,
        FaceTrackingUninitialized = 6,
    }
    public enum TrackerLodFlagMode : long
    {
        Auto = 2,
        ForceFalse = 0,
        ForceTrue = 1,
    }
    public enum TrackerLodValueMode : long
    {
        Auto = 2,
        Force0 = 0,
        Force1 = 1,
    }
    public enum TrackerMode : long
    {
        None = 0,
        Audio = 1,
        Video = 2,
        AudioVideo = 3,
    }
    public enum TrackerPromptEvent : long
    {
        LODCameraRecommendDisable = 0,
    }
    public enum TrackerType : long
    {
        None = 0,
        Face = 1,
        UpperBody = 2,
    }
    public enum TriStateBoolean : long
    {
        False = 2,
        True = 1,
        Unknown = 0,
    }
    public enum TweenStatus : long
    {
        Canceled = 0,
        Completed = 1,
    }
    public enum UICaptureMode : long
    {
        All = 0,
        None = 1,
    }
    public enum UIDragDetectorBoundingBehavior : long
    {
        Automatic = 0,
        EntireObject = 1,
        HitPoint = 2,
    }
    public enum UIDragDetectorDragRelativity : long
    {
        Absolute = 0,
        Relative = 1,
    }
    public enum UIDragDetectorDragSpace : long
    {
        Parent = 0,
        LayerCollector = 1,
        Reference = 2,
    }
    public enum UIDragDetectorDragStyle : long
    {
        TranslatePlane = 0,
        TranslateLine = 1,
        Rotate = 2,
        Scriptable = 3,
    }
    public enum UIDragDetectorResponseStyle : long
    {
        Offset = 0,
        Scale = 1,
        CustomOffset = 2,
        CustomScale = 3,
    }
    public enum UIDragSpeedAxisMapping : long
    {
        XY = 0,
        XX = 1,
        YY = 2,
    }
    public enum UIFlexAlignment : long
    {
        None = 0,
        Fill = 1,
        SpaceAround = 2,
        SpaceBetween = 3,
        SpaceEvenly = 4,
    }
    public enum UIFlexMode : long
    {
        None = 0,
        Grow = 1,
        Shrink = 2,
        Fill = 3,
        Custom = 4,
    }
    public enum UIParticleEmitterShape : long
    {
        Point = 0,
        Box = 1,
        Circle = 2,
        Ring = 3,
    }
    public enum UIScaleDetectorResponseStyle : long
    {
        Offset = 0,
        Scale = 1,
    }
    public enum UIScaleDetectorScaleStyle : long
    {
        Edges = 0,
        Corners = 1,
        Uniform = 2,
    }
    public enum UITheme : long
    {
        Light = 0,
        Dark = 1,
    }
    public enum UiMessageType : long
    {
        UiMessageError = 0,
        UiMessageInfo = 1,
    }
    public enum UpdateState : long
    {
        UpdateNotAvailable = 0,
        UpdateAvailable = 1,
        UpdateInProgress = 2,
        UpdateReady = 3,
        UpdateFailed = 4,
    }
    public enum UploadCaptureResult : long
    {
        Success = 0,
        NeedPermission = 1,
        CaptureModerated = 2,
        CaptureNotInGallery = 3,
        IneligibleCapture = 4,
        UploadQuotaReached = 5,
    }
    public enum UsageContext : long
    {
        Default = 0,
        Preview = 1,
    }
    public enum UserCFrame : long
    {
        Head = 0,
        LeftHand = 1,
        RightHand = 2,
        Floor = 3,
    }
    public enum UserInputState : long
    {
        Begin = 0,
        Change = 1,
        End = 2,
        Cancel = 3,
        None = 4,
    }
    public enum UserInputType : long
    {
        None = 0,
        MouseButton1 = 1,
        MouseButton2 = 2,
        MouseButton3 = 3,
        MouseWheel = 4,
        MouseMovement = 5,
        Keyboard = 6,
        Touch = 7,
        Gamepad1 = 8,
        Gamepad2 = 9,
        Gamepad3 = 10,
        Gamepad4 = 11,
        Gamepad5 = 12,
        Gamepad6 = 13,
        Gamepad7 = 14,
        Gamepad8 = 15,
        Accelerometer = 16,
        Gyro = 17,
        Gamepad = 18,
        TextInput = 19,
        Voice = 20,
        Focus = 21,
    }
    public enum VRComfortSetting : long
    {
        Comfort = 0,
        Normal = 1,
        Expert = 2,
        Custom = 3,
    }
    public enum VRControllerModelMode : long
    {
        Disabled = 0,
        Transparent = 1,
    }
    public enum VRDeviceType : long
    {
        Unknown = 0,
        OculusRift = 1,
        HTCVive = 2,
        ValveIndex = 3,
        OculusQuest = 4,
    }
    public enum VRLaserPointerMode : long
    {
        Disabled = 0,
        Pointer = 1,
        DualPointer = 2,
    }
    public enum VRSafetyBubbleMode : long
    {
        NoOne = 0,
        OnlyFriends = 1,
        Anyone = 2,
    }
    public enum VRScaling : long
    {
        World = 0,
        Off = 1,
    }
    public enum VRSessionState : long
    {
        Undefined = 0,
        Idle = 1,
        Visible = 2,
        Focused = 3,
        Stopping = 4,
    }
    public enum VRTouchpad : long
    {
        Left = 0,
        Right = 1,
    }
    public enum VRTouchpadMode : long
    {
        Touch = 0,
        VirtualThumbstick = 1,
        ABXY = 2,
    }
    public enum VelocityConstraintMode : long
    {
        Vector = 0,
        Line = 1,
        Plane = 2,
    }
    public enum VerticalAlignment : long
    {
        Top = 0,
        Center = 1,
        Bottom = 2,
    }
    public enum VerticalScrollBarPosition : long
    {
        Right = 0,
        Left = 1,
    }
    public enum VibrationMotor : long
    {
        Large = 0,
        Small = 1,
        LeftTrigger = 2,
        RightTrigger = 3,
        LeftHand = 4,
        RightHand = 5,
    }
    public enum VideoCaptureResult : long
    {
        Success = 0,
        OtherError = 1,
        ScreenSizeChanged = 2,
        TimeLimitReached = 3,
    }
    public enum VideoCaptureStartedResult : long
    {
        Success = 0,
        OtherError = 1,
        CapturingAlready = 2,
        NoDeviceSupport = 3,
        NoSpaceOnDevice = 4,
    }
    public enum VideoDeviceCaptureQuality : long
    {
        Default = 0,
        Low = 1,
        Medium = 2,
        High = 3,
    }
    public enum VideoError : long
    {
        Ok = 0,
        Eof = 1,
        EAgain = 2,
        BadParameter = 3,
        AllocFailed = 4,
        CodecInitFailed = 5,
        CodecCloseFailed = 6,
        DecodeFailed = 7,
        ParsingFailed = 8,
        Unsupported = 9,
        Generic = 10,
        DownloadFailed = 11,
        StreamNotFound = 12,
        EncodeFailed = 13,
        CreateFailed = 14,
        NoPermission = 15,
        NoService = 16,
        ReleaseFailed = 17,
        Unknown = 18,
    }
    public enum VideoSampleSize : long
    {
        Small = 0,
        Medium = 1,
        Large = 2,
        Full = 3,
    }
    public enum ViewMode : long
    {
        None = 0,
        GeometryComplexity = 1,
        Transparent = 2,
        Decal = 3,
    }
    public enum VirtualCursorMode : long
    {
        Default = 0,
        Disabled = 1,
        Enabled = 2,
    }
    public enum VirtualInputMode : long
    {
        None = 0,
        Recording = 1,
        Playing = 2,
    }
    public enum VoiceChatDistanceAttenuationType : long
    {
        Inverse = 0,
        Legacy = 1,
    }
    public enum VoiceChatState : long
    {
        Idle = 0,
        Joining = 1,
        JoiningRetry = 2,
        Joined = 3,
        Leaving = 4,
        Ended = 5,
        Failed = 6,
    }
    public enum VoiceClientLeaveReasons : long
    {
        Unknown = 0,
        ClientNetworkDisconnected = 1,
        PlayerLeft = 2,
        ClientShutdown = 3,
        PublishFailed = 4,
        RejoinReceived = 5,
        VoiceReboot = 6,
        ImguiDebugLeave = 7,
        LuaInitiated = 8,
    }
    public enum VoiceControlPath : long
    {
        Publish = 0,
        Subscribe = 1,
        Join = 2,
    }
    public enum VolumetricAudio : long
    {
        Disabled = 0,
        Automatic = 1,
        Enabled = 2,
    }
    public enum WaterDirection : long
    {
        NegX = 0,
        X = 1,
        NegY = 2,
        Y = 3,
        NegZ = 4,
        Z = 5,
    }
    public enum WaterForce : long
    {
        None = 0,
        Small = 1,
        Medium = 2,
        Strong = 3,
        Max = 4,
    }
    public enum WebSocketState : long
    {
        Connecting = 0,
        Open = 1,
        Closing = 2,
        Closed = 3,
    }
    public enum WebStreamClientState : long
    {
        Connecting = 0,
        Open = 1,
        Error = 2,
        Closed = 3,
    }
    public enum WebStreamClientType : long
    {
        SSE = 0,
        RawStream = 1,
        WebSocket = 2,
    }
    public enum WeldConstraintPreserve : long
    {
        All = 0,
        None = 1,
        Touching = 2,
    }
    public enum WhisperChatPrivacyMode : long
    {
        AllUsers = 0,
        NoOne = 1,
    }
    public enum WorkspaceMaterialMode : long
    {
        Compressed = 1,
        Uncompressed = 2,
    }
    public enum WrapLayerAutoSkin : long
    {
        Disabled = 0,
        EnabledPreserve = 1,
        EnabledOverride = 2,
    }
    public enum WrapLayerDebugMode : long
    {
        None = 0,
        BoundCage = 1,
        LayerCage = 2,
        BoundCageAndLinks = 3,
        Reference = 4,
        Rbf = 5,
        OuterCage = 6,
        ReferenceMeshAfterMorph = 7,
        HSROuterDetail = 8,
        HSROuter = 9,
        HSRInner = 10,
        HSRInnerReverse = 11,
        LayerCageFittedToBase = 12,
        LayerCageFittedToPrev = 13,
        PreWrapDeformerOuterCage = 14,
    }
    public enum WrapTargetDebugMode : long
    {
        None = 0,
        TargetCageOriginal = 1,
        TargetCageCompressed = 2,
        TargetCageInterface = 3,
        TargetLayerCageOriginal = 4,
        TargetLayerCageCompressed = 5,
        TargetLayerInterface = 6,
        Rbf = 7,
        OuterCageDetail = 8,
        PreWrapDeformerCage = 9,
    }
    public enum ZIndexBehavior : long
    {
        Global = 0,
        Sibling = 1,
    }
    public enum environmentalPhysicsThrottle : long
    {
        DefaultAuto = 0,
        Disabled = 1,
        Always = 2,
        Skip2 = 3,
        Skip4 = 4,
        Skip8 = 5,
        Skip16 = 6,
    }
}

public partial class Instance : LuaObject
{
    public bool Archivable
    {
        get => Get<bool>("Archivable")!;
        set => Set("Archivable", value);
    }
    public bool CanReplicate
    {
        get => Get<bool>("CanReplicate")!;
        set => Set("CanReplicate", value);
    }
    public SecurityCapabilities Capabilities
    {
        get => Get<SecurityCapabilities>("Capabilities")!;
        set => Set("Capabilities", value);
    }
    public string ClassName
    {
        get => Get<string>("ClassName")!;
        set => Set("ClassName", value);
    }
    public bool DefinesCapabilities
    {
        get => Get<bool>("DefinesCapabilities")!;
        set => Set("DefinesCapabilities", value);
    }
    public bool IsInSandbox
    {
        get => Get<bool>("IsInSandbox")!;
        set => Set("IsInSandbox", value);
    }
    public string Name
    {
        get => Get<string>("Name")!;
        set => Set("Name", value);
    }
    public double NetworkId
    {
        get => Get<double>("NetworkId")!;
        set => Set("NetworkId", value);
    }
    public Instance? Parent
    {
        get => Get<Instance?>("Parent")!;
        set => Set("Parent", value);
    }
    public string ReplicationGroup
    {
        get => Get<string>("ReplicationGroup")!;
        set => Set("ReplicationGroup", value);
    }
    public Enum.ReplicationMode ReplicationMode
    {
        get => Get<Enum.ReplicationMode>("ReplicationMode")!;
        set => Set("ReplicationMode", value);
    }
    public bool Sandboxed
    {
        get => Get<bool>("Sandboxed")!;
        set => Set("Sandboxed", value);
    }
    public string SerializedOverrides
    {
        get => Get<string>("SerializedOverrides")!;
        set => Set("SerializedOverrides", value);
    }
    public UniqueId UniqueId
    {
        get => Get<UniqueId>("UniqueId")!;
        set => Set("UniqueId", value);
    }
    public Signal AncestryChanged
    {
        get => Get<Signal>("AncestryChanged")!;
    }
    public Signal AttributeChanged
    {
        get => Get<Signal>("AttributeChanged")!;
    }
    public Signal Changed
    {
        get => Get<Signal>("Changed")!;
    }
    public Signal ChildAdded
    {
        get => Get<Signal>("ChildAdded")!;
    }
    public Signal ChildRemoved
    {
        get => Get<Signal>("ChildRemoved")!;
    }
    public Signal DescendantAdded
    {
        get => Get<Signal>("DescendantAdded")!;
    }
    public Signal DescendantRemoving
    {
        get => Get<Signal>("DescendantRemoving")!;
    }
    public Signal Destroying
    {
        get => Get<Signal>("Destroying")!;
    }
    public void AddTag(string tag) => Call("AddTag", [tag]);
    /// <summary>Destroys the instance children.</summary>
    public void ClearAllChildren() => Call("ClearAllChildren", []);
    /// <summary>Returns a copy if Archivable, otherwise nil.</summary>
    public Instance? Clone() => Call<Instance?>("Clone", [])!;
    /// <summary>Destroys the instance and its descendants.</summary>
    public void Destroy() => Call("Destroy", []);
    public Instance? FindFirstAncestor(string name) => Call<Instance?>("FindFirstAncestor", [name])!;
    public Instance? FindFirstAncestorOfClass(string className) => Call<Instance?>("FindFirstAncestorOfClass", [className])!;
    public Instance? FindFirstAncestorWhichIsA(string className) => Call<Instance?>("FindFirstAncestorWhichIsA", [className])!;
    /// <summary>Finds a child by name.</summary>
    public Instance? FindFirstChild(string name, bool? recursive = null) => Call<Instance?>("FindFirstChild", [name, recursive])!;
    public Instance? FindFirstChildOfClass(string className) => Call<Instance?>("FindFirstChildOfClass", [className])!;
    public Instance? FindFirstChildWhichIsA(string className, bool? recursive = null) => Call<Instance?>("FindFirstChildWhichIsA", [className, recursive])!;
    /// <summary>Finds the first accessible descendant with this name.</summary>
    public Instance? FindFirstDescendant(string name) => Call<Instance?>("FindFirstDescendant", [name])!;
    public object? GetActor(params object?[] arguments) => Call<object?>("GetActor", arguments)!;
    public object? GetAttribute(string name) => Call<object?>("GetAttribute", [name])!;
    public Signal GetAttributeChangedSignal(string name) => Call<Signal>("GetAttributeChangedSignal", [name])!;
    public LuaTable GetAttributes() => Call<LuaTable>("GetAttributes", [])!;
    public Instance[] GetChildren() => Call<Instance[]>("GetChildren", [])!;
    public Instance[] GetDescendants() => Call<Instance[]>("GetDescendants", [])!;
    public string GetFullName() => Call<string>("GetFullName", [])!;
    public object? GetProperties(params object?[] arguments) => Call<object?>("GetProperties", arguments)!;
    public Signal? GetPropertyChangedSignal(string name) => Call<Signal?>("GetPropertyChangedSignal", [name])!;
    public string[] GetTags() => Call<string[]>("GetTags", [])!;
    public bool HasTag(string tag) => Call<bool>("HasTag", [tag])!;
    public bool IsA(string className) => Call<bool>("IsA", [className])!;
    public bool IsAncestorOf(Instance other) => Call<bool>("IsAncestorOf", [other])!;
    public bool IsDescendantOf(Instance other) => Call<bool>("IsDescendantOf", [other])!;
    public void RemoveTag(string tag) => Call("RemoveTag", [tag]);
    public void SetAttribute(string name, object? value = null) => Call("SetAttribute", [name, value]);
    /// <summary>Returns nil after the optional timeout.</summary>
    public Task<Instance?> WaitForChildAsync(string name, double? timeout = null) => CallAsync<Instance?>("WaitForChild", [name, timeout]);
    public Instance? WaitForChildOfClass(string className, double? timeout = null) => Call<Instance?>("WaitForChildOfClass", [className, timeout])!;
}

public partial class Service : Instance
{
    protected internal Service(Handle handle) : base(handle) { }
}

public partial class AccountService : Service
{
    protected internal AccountService(Handle handle) : base(handle) { }
    public object? CreateGame(object? arg1, string arg2) => Call<object?>("CreateGame", [arg1, arg2])!;
    public object? CreateToken() => Call<object?>("CreateToken", [])!;
    public object? DeleteBanner() => Call<object?>("DeleteBanner", [])!;
    public object? GetAccount(object? arg1, string arg2) => Call<object?>("GetAccount", [arg1, arg2])!;
    public object? GetAccountGames(object? arg1, string arg2) => Call<object?>("GetAccountGames", [arg1, arg2])!;
    public object? GetAccountMarketplace(object? arg1, string arg2) => Call<object?>("GetAccountMarketplace", [arg1, arg2])!;
    public object? GetMe() => Call<object?>("GetMe", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? ListMyGames() => Call<object?>("ListMyGames", [])!;
    public object? ListTokens(object? arg1, bool arg2) => Call<object?>("ListTokens", [arg1, arg2])!;
    public object? RevokeToken(object? arg1, string arg2) => Call<object?>("RevokeToken", [arg1, arg2])!;
    public object? UpdateMe() => Call<object?>("UpdateMe", [])!;
    public object? UploadAvatar() => Call<object?>("UploadAvatar", [])!;
    public object? UploadBanner() => Call<object?>("UploadBanner", [])!;
}

public partial class Model : Instance
{
    protected internal Model(Handle handle) : base(handle) { }
    public Model() : base(Create("Model")) { }
    public Model(Instance? parent) : base(Create("Model")) => Parent = parent!;
    public Enum.ModelLevelOfDetail LevelOfDetail
    {
        get => Get<Enum.ModelLevelOfDetail>("LevelOfDetail")!;
        set => Set("LevelOfDetail", value);
    }
    public CFrame ModelMeshCFrame
    {
        get => Get<CFrame>("ModelMeshCFrame")!;
        set => Set("ModelMeshCFrame", value);
    }
    public Vector3 ModelMeshSize
    {
        get => Get<Vector3>("ModelMeshSize")!;
        set => Set("ModelMeshSize", value);
    }
    public object? ModelStreamingMode
    {
        get => Get<object?>("ModelStreamingMode")!;
        set => Set("ModelStreamingMode", value);
    }
    public bool NeedsPivotMigration
    {
        get => Get<bool>("NeedsPivotMigration")!;
        set => Set("NeedsPivotMigration", value);
    }
    public CFrame Pivot
    {
        get => Get<CFrame>("Pivot")!;
        set => Set("Pivot", value);
    }
    public Part? PrimaryPart
    {
        get => Get<Part?>("PrimaryPart")!;
        set => Set("PrimaryPart", value);
    }
    public double ScaleFactor
    {
        get => Get<double>("ScaleFactor")!;
        set => Set("ScaleFactor", value);
    }
    public CFrame WorldPivot
    {
        get => Get<CFrame>("WorldPivot")!;
        set => Set("WorldPivot", value);
    }
    public object? AddPersistentPlayer() => Call<object?>("AddPersistentPlayer", [])!;
    /// <summary>Returns bounding-box orientation and size.</summary>
    public (CFrame, Vector3) GetBoundingBox() => Call<(CFrame, Vector3)>("GetBoundingBox", [])!;
    public Vector3 GetExtentsSize() => Call<Vector3>("GetExtentsSize", [])!;
    public object? GetPersistentPlayers() => Call<object?>("GetPersistentPlayers", [])!;
    public CFrame GetPivot() => Call<CFrame>("GetPivot", [])!;
    public CFrame GetPrimaryPartCFrame() => Call<CFrame>("GetPrimaryPartCFrame", [])!;
    public double GetScale() => Call<double>("GetScale", [])!;
    public object? MakeJoints() => Call<object?>("MakeJoints", [])!;
    public void MoveTo(Vector3 position) => Call("MoveTo", [position]);
    public void PivotTo(CFrame cframe) => Call("PivotTo", [cframe]);
    public object? PreviewPose() => Call<object?>("PreviewPose", [])!;
    public object? RemovePersistentPlayer() => Call<object?>("RemovePersistentPlayer", [])!;
    public void ScaleTo(double scale) => Call("ScaleTo", [scale]);
    public void SetPrimaryPartCFrame(CFrame cframe) => Call("SetPrimaryPartCFrame", [cframe]);
    public void TranslateBy(Vector3 offset) => Call("TranslateBy", [offset]);
}

public partial class Actor : Model
{
    protected internal Actor(Handle handle) : base(handle) { }
    public Actor() : base(Create("Actor")) { }
    public Actor(Instance? parent) : base(Create("Actor")) => Parent = parent!;
    public object? BindToMessage(string topic) => Call<object?>("BindToMessage", [topic])!;
    public object? BindToMessageParallel(string topic) => Call<object?>("BindToMessageParallel", [topic])!;
    public object? SendMessage(string topic) => Call<object?>("SendMessage", [topic])!;
}

public partial class Adorn : Instance
{
    protected internal Adorn(Handle handle) : base(handle) { }
}

public partial class Aerodynamics : Service
{
    protected internal Aerodynamics(Handle handle) : base(handle) { }
    public double AreaMultiplier
    {
        get => Get<double>("AreaMultiplier")!;
        set => Set("AreaMultiplier", value);
    }
    public object? Atmosphere
    {
        get => Get<object?>("Atmosphere")!;
        set => Set("Atmosphere", value);
    }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double DensityScaleHeight
    {
        get => Get<double>("DensityScaleHeight")!;
        set => Set("DensityScaleHeight", value);
    }
    public Vector3 DirectionalDrag
    {
        get => Get<Vector3>("DirectionalDrag")!;
        set => Set("DirectionalDrag", value);
    }
    public double DragCoefficient
    {
        get => Get<double>("DragCoefficient")!;
        set => Set("DragCoefficient", value);
    }
    public double Efficiency
    {
        get => Get<double>("Efficiency")!;
        set => Set("Efficiency", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public Vector3 Gust
    {
        get => Get<Vector3>("Gust")!;
        set => Set("Gust", value);
    }
    public double GustFrequency
    {
        get => Get<double>("GustFrequency")!;
        set => Set("GustFrequency", value);
    }
    public double GustWavelength
    {
        get => Get<double>("GustWavelength")!;
        set => Set("GustWavelength", value);
    }
    public double IncidenceAngle
    {
        get => Get<double>("IncidenceAngle")!;
        set => Set("IncidenceAngle", value);
    }
    public double LiftMultiplier
    {
        get => Get<double>("LiftMultiplier")!;
        set => Set("LiftMultiplier", value);
    }
    public double MaxForce
    {
        get => Get<double>("MaxForce")!;
        set => Set("MaxForce", value);
    }
    public double MaxLift
    {
        get => Get<double>("MaxLift")!;
        set => Set("MaxLift", value);
    }
    public double MaxSpeed
    {
        get => Get<double>("MaxSpeed")!;
        set => Set("MaxSpeed", value);
    }
    public double MaxTorque
    {
        get => Get<double>("MaxTorque")!;
        set => Set("MaxTorque", value);
    }
    public double MetersPerUnit
    {
        get => Get<double>("MetersPerUnit")!;
        set => Set("MetersPerUnit", value);
    }
    public double MinSpeed
    {
        get => Get<double>("MinSpeed")!;
        set => Set("MinSpeed", value);
    }
    public double MinimumDimension
    {
        get => Get<double>("MinimumDimension")!;
        set => Set("MinimumDimension", value);
    }
    public object? Mode
    {
        get => Get<object?>("Mode")!;
        set => Set("Mode", value);
    }
    public object? NormalAxis
    {
        get => Get<object?>("NormalAxis")!;
        set => Set("NormalAxis", value);
    }
    public Vector3 PressureOffset
    {
        get => Get<Vector3>("PressureOffset")!;
        set => Set("PressureOffset", value);
    }
    public double ProfileDrag
    {
        get => Get<double>("ProfileDrag")!;
        set => Set("ProfileDrag", value);
    }
    public double ReferenceHeight
    {
        get => Get<double>("ReferenceHeight")!;
        set => Set("ReferenceHeight", value);
    }
    public double SoundSpeed
    {
        get => Get<double>("SoundSpeed")!;
        set => Set("SoundSpeed", value);
    }
    public double StallAngle
    {
        get => Get<double>("StallAngle")!;
        set => Set("StallAngle", value);
    }
    public double ThinRatio
    {
        get => Get<double>("ThinRatio")!;
        set => Set("ThinRatio", value);
    }
    public bool WakeSleeping
    {
        get => Get<bool>("WakeSleeping")!;
        set => Set("WakeSleeping", value);
    }
    public double WaterDensity
    {
        get => Get<double>("WaterDensity")!;
        set => Set("WaterDensity", value);
    }
    public double WaveDrag
    {
        get => Get<double>("WaveDrag")!;
        set => Set("WaveDrag", value);
    }
    public Vector3 Wind
    {
        get => Get<Vector3>("Wind")!;
        set => Set("Wind", value);
    }
    public Vector3 WindShear
    {
        get => Get<Vector3>("WindShear")!;
        set => Set("WindShear", value);
    }
    public object? ResetToDefaults() => Call<object?>("ResetToDefaults", [])!;
}

public partial class Constraint : Instance
{
    protected internal Constraint(Handle handle) : base(handle) { }
    public Constraint() : base(Create("Constraint")) { }
    public Constraint(Instance? parent) : base(Create("Constraint")) => Parent = parent!;
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public object? Attachment0
    {
        get => Get<object?>("Attachment0")!;
        set => Set("Attachment0", value);
    }
    public object? Attachment1
    {
        get => Get<object?>("Attachment1")!;
        set => Set("Attachment1", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class AlignOrientation : Constraint
{
    protected internal AlignOrientation(Handle handle) : base(handle) { }
    public AlignOrientation() : base(Create("AlignOrientation")) { }
    public AlignOrientation(Instance? parent) : base(Create("AlignOrientation")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public object? AlignType
    {
        get => Get<object?>("AlignType")!;
        set => Set("AlignType", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Vector3 LookAtPosition
    {
        get => Get<Vector3>("LookAtPosition")!;
        set => Set("LookAtPosition", value);
    }
    public double MaxAngularVelocity
    {
        get => Get<double>("MaxAngularVelocity")!;
        set => Set("MaxAngularVelocity", value);
    }
    public double MaxTorque
    {
        get => Get<double>("MaxTorque")!;
        set => Set("MaxTorque", value);
    }
    public object? Mode
    {
        get => Get<object?>("Mode")!;
        set => Set("Mode", value);
    }
    public Vector3 PrimaryAxis
    {
        get => Get<Vector3>("PrimaryAxis")!;
        set => Set("PrimaryAxis", value);
    }
    public bool PrimaryAxisOnly
    {
        get => Get<bool>("PrimaryAxisOnly")!;
        set => Set("PrimaryAxisOnly", value);
    }
    public bool ReactionTorqueEnabled
    {
        get => Get<bool>("ReactionTorqueEnabled")!;
        set => Set("ReactionTorqueEnabled", value);
    }
    public double Responsiveness
    {
        get => Get<double>("Responsiveness")!;
        set => Set("Responsiveness", value);
    }
    public bool RigidityEnabled
    {
        get => Get<bool>("RigidityEnabled")!;
        set => Set("RigidityEnabled", value);
    }
    public Vector3 SecondaryAxis
    {
        get => Get<Vector3>("SecondaryAxis")!;
        set => Set("SecondaryAxis", value);
    }
}

public partial class Constraint2D : Instance
{
    protected internal Constraint2D(Handle handle) : base(handle) { }
}

public partial class AlignOrientation2D : Constraint2D
{
    protected internal AlignOrientation2D(Handle handle) : base(handle) { }
    public AlignOrientation2D() : base(Create("AlignOrientation2D")) { }
    public AlignOrientation2D(Instance? parent) : base(Create("AlignOrientation2D")) => Parent = parent!;
}

public partial class AlignPosition2D : Constraint2D
{
    protected internal AlignPosition2D(Handle handle) : base(handle) { }
    public AlignPosition2D() : base(Create("AlignPosition2D")) { }
    public AlignPosition2D(Instance? parent) : base(Create("AlignPosition2D")) => Parent = parent!;
}

public partial class LightingEffect : Instance
{
    protected internal LightingEffect(Handle handle) : base(handle) { }
    public LightingEffect() : base(Create("LightingEffect")) { }
    public LightingEffect(Instance? parent) : base(Create("LightingEffect")) => Parent = parent!;
    public object? AntiAliasingEffect
    {
        get => Get<object?>("AntiAliasingEffect")!;
        set => Set("AntiAliasingEffect", value);
    }
    public object? Atmosphere
    {
        get => Get<object?>("Atmosphere")!;
        set => Set("Atmosphere", value);
    }
    public double Bias
    {
        get => Get<double>("Bias")!;
        set => Set("Bias", value);
    }
    public bool BloomEffect
    {
        get => Get<bool>("BloomEffect")!;
        set => Set("BloomEffect", value);
    }
    public double BlurEffect
    {
        get => Get<double>("BlurEffect")!;
        set => Set("BlurEffect", value);
    }
    public bool CastShadows
    {
        get => Get<bool>("CastShadows")!;
        set => Set("CastShadows", value);
    }
    public object? Clouds
    {
        get => Get<object?>("Clouds")!;
        set => Set("Clouds", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public Color3 ColorCorrectionEffect
    {
        get => Get<Color3>("ColorCorrectionEffect")!;
        set => Set("ColorCorrectionEffect", value);
    }
    public double Cover
    {
        get => Get<double>("Cover")!;
        set => Set("Cover", value);
    }
    public Color3 Decay
    {
        get => Get<Color3>("Decay")!;
        set => Set("Decay", value);
    }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double DepthOfFieldEffect
    {
        get => Get<double>("DepthOfFieldEffect")!;
        set => Set("DepthOfFieldEffect", value);
    }
    public object? DitheringEffect
    {
        get => Get<object?>("DitheringEffect")!;
        set => Set("DitheringEffect", value);
    }
    public double DustAmount
    {
        get => Get<double>("DustAmount")!;
        set => Set("DustAmount", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FXAA
    {
        get => Get<bool>("FXAA")!;
        set => Set("FXAA", value);
    }
    public double Feather
    {
        get => Get<double>("Feather")!;
        set => Set("Feather", value);
    }
    public double Glare
    {
        get => Get<double>("Glare")!;
        set => Set("Glare", value);
    }
    public Color3 GroundColor
    {
        get => Get<Color3>("GroundColor")!;
        set => Set("GroundColor", value);
    }
    public double Haze
    {
        get => Get<double>("Haze")!;
        set => Set("Haze", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public Color3 HorizonColor
    {
        get => Get<Color3>("HorizonColor")!;
        set => Set("HorizonColor", value);
    }
    public double Intensity
    {
        get => Get<double>("Intensity")!;
        set => Set("Intensity", value);
    }
    public bool MSAA
    {
        get => Get<bool>("MSAA")!;
        set => Set("MSAA", value);
    }
    public double MaxDistance
    {
        get => Get<double>("MaxDistance")!;
        set => Set("MaxDistance", value);
    }
    public double Midpoint
    {
        get => Get<double>("Midpoint")!;
        set => Set("Midpoint", value);
    }
    public double Offset
    {
        get => Get<double>("Offset")!;
        set => Set("Offset", value);
    }
    public double Quality
    {
        get => Get<double>("Quality")!;
        set => Set("Quality", value);
    }
    public object? RenderQualityEffect
    {
        get => Get<object?>("RenderQualityEffect")!;
        set => Set("RenderQualityEffect", value);
    }
    public double ResolutionScale
    {
        get => Get<double>("ResolutionScale")!;
        set => Set("ResolutionScale", value);
    }
    public double Roundness
    {
        get => Get<double>("Roundness")!;
        set => Set("Roundness", value);
    }
    public double SSAOEffect
    {
        get => Get<double>("SSAOEffect")!;
        set => Set("SSAOEffect", value);
    }
    public double SampleCount
    {
        get => Get<double>("SampleCount")!;
        set => Set("SampleCount", value);
    }
    public object? ScreenSpaceReflectionsEffect
    {
        get => Get<object?>("ScreenSpaceReflectionsEffect")!;
        set => Set("ScreenSpaceReflectionsEffect", value);
    }
    public double ShadowIntensity
    {
        get => Get<double>("ShadowIntensity")!;
        set => Set("ShadowIntensity", value);
    }
    public double ShadowMaxDistance
    {
        get => Get<double>("ShadowMaxDistance")!;
        set => Set("ShadowMaxDistance", value);
    }
    public double ShadowScale
    {
        get => Get<double>("ShadowScale")!;
        set => Set("ShadowScale", value);
    }
    public double ShadowSoftness
    {
        get => Get<double>("ShadowSoftness")!;
        set => Set("ShadowSoftness", value);
    }
    public double ShadowSpeed
    {
        get => Get<double>("ShadowSpeed")!;
        set => Set("ShadowSpeed", value);
    }
    public Color3 SkyColor
    {
        get => Get<Color3>("SkyColor")!;
        set => Set("SkyColor", value);
    }
    public double Spread
    {
        get => Get<double>("Spread")!;
        set => Set("Spread", value);
    }
    public double Stride
    {
        get => Get<double>("Stride")!;
        set => Set("Stride", value);
    }
    public Vector3 SunDirection
    {
        get => Get<Vector3>("SunDirection")!;
        set => Set("SunDirection", value);
    }
    public double SunIntensity
    {
        get => Get<double>("SunIntensity")!;
        set => Set("SunIntensity", value);
    }
    public object? SunRaysEffect
    {
        get => Get<object?>("SunRaysEffect")!;
        set => Set("SunRaysEffect", value);
    }
    public bool TAA
    {
        get => Get<bool>("TAA")!;
        set => Set("TAA", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public object? VignetteEffect
    {
        get => Get<object?>("VignetteEffect")!;
        set => Set("VignetteEffect", value);
    }
}

public partial class AmbientOcclusionDetailEffect : LightingEffect
{
    protected internal AmbientOcclusionDetailEffect(Handle handle) : base(handle) { }
    public AmbientOcclusionDetailEffect() : base(Create("AmbientOcclusionDetailEffect")) { }
    public AmbientOcclusionDetailEffect(Instance? parent) : base(Create("AmbientOcclusionDetailEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class AngularVelocity2D : Constraint2D
{
    protected internal AngularVelocity2D(Handle handle) : base(handle) { }
    public AngularVelocity2D() : base(Create("AngularVelocity2D")) { }
    public AngularVelocity2D(Instance? parent) : base(Create("AngularVelocity2D")) => Parent = parent!;
}

public partial class Image : Instance
{
    protected internal Image(Handle handle) : base(handle) { }
    public Image() : base(Create("Image")) { }
    public Image(Instance? parent) : base(Create("Image")) => Parent = parent!;
    public Vector2 Size
    {
        get => Get<Vector2>("Size")!;
        set => Set("Size", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
    public object? DrawCircle() => Call<object?>("DrawCircle", [])!;
    public object? DrawImage() => Call<object?>("DrawImage", [])!;
    public object? DrawLine() => Call<object?>("DrawLine", [])!;
    public object? DrawRectangle() => Call<object?>("DrawRectangle", [])!;
    public object? ReadPixelsBuffer(Vector2 position, Vector2 size, byte[] pixels) => Call<object?>("ReadPixelsBuffer", [position, size, pixels])!;
    public object? WritePixelsBuffer(Vector2 position, Vector2 size, byte[] pixels) => Call<object?>("WritePixelsBuffer", [position, size, pixels])!;
}

public partial class AnimatedImageInstance : Image
{
    protected internal AnimatedImageInstance(Handle handle) : base(handle) { }
}

public partial class Animation : Instance
{
    protected internal Animation(Handle handle) : base(handle) { }
    public Animation() : base(Create("Animation")) { }
    public Animation(Instance? parent) : base(Create("Animation")) => Parent = parent!;
    public string AnimationId
    {
        get => Get<string>("AnimationId")!;
        set => Set("AnimationId", value);
    }
    public double ClipIndex
    {
        get => Get<double>("ClipIndex")!;
        set => Set("ClipIndex", value);
    }
    public string ClipName
    {
        get => Get<string>("ClipName")!;
        set => Set("ClipName", value);
    }
    public bool Looped
    {
        get => Get<bool>("Looped")!;
        set => Set("Looped", value);
    }
    public object? Priority
    {
        get => Get<object?>("Priority")!;
        set => Set("Priority", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
}

public partial class AnimationClip : Instance
{
    protected internal AnimationClip(Handle handle) : base(handle) { }
    public bool Loop
    {
        get => Get<bool>("Loop")!;
        set => Set("Loop", value);
    }
    public object? Priority
    {
        get => Get<object?>("Priority")!;
        set => Set("Priority", value);
    }
}

public partial class AnimationController : Instance
{
    protected internal AnimationController(Handle handle) : base(handle) { }
    public AnimationController() : base(Create("AnimationController")) { }
    public AnimationController(Instance? parent) : base(Create("AnimationController")) => Parent = parent!;
    public object? MeshPart
    {
        get => Get<object?>("MeshPart")!;
        set => Set("MeshPart", value);
    }
    public Signal AnimationPlayed
    {
        get => Get<Signal>("AnimationPlayed")!;
    }
    public object? GetPlayingAnimationTracks() => Call<object?>("GetPlayingAnimationTracks", [])!;
    public object? LoadAnimation() => Call<object?>("LoadAnimation", [])!;
}

public partial class AnimationTrack : Instance
{
    protected internal AnimationTrack(Handle handle) : base(handle) { }
    public object? Animation
    {
        get => Get<object?>("Animation")!;
        set => Set("Animation", value);
    }
    public bool IsPlaying
    {
        get => Get<bool>("IsPlaying")!;
        set => Set("IsPlaying", value);
    }
    public double Length
    {
        get => Get<double>("Length")!;
        set => Set("Length", value);
    }
    public bool Looped
    {
        get => Get<bool>("Looped")!;
        set => Set("Looped", value);
    }
    public object? Priority
    {
        get => Get<object?>("Priority")!;
        set => Set("Priority", value);
    }
    public double Speed
    {
        get => Get<double>("Speed")!;
        set => Set("Speed", value);
    }
    public double TimePosition
    {
        get => Get<double>("TimePosition")!;
        set => Set("TimePosition", value);
    }
    public double WeightCurrent
    {
        get => Get<double>("WeightCurrent")!;
        set => Set("WeightCurrent", value);
    }
    public double WeightTarget
    {
        get => Get<double>("WeightTarget")!;
        set => Set("WeightTarget", value);
    }
    public Signal DidLoop
    {
        get => Get<Signal>("DidLoop")!;
    }
    public Signal Ended
    {
        get => Get<Signal>("Ended")!;
    }
    public Signal KeyframeReached
    {
        get => Get<Signal>("KeyframeReached")!;
    }
    public Signal Stopped
    {
        get => Get<Signal>("Stopped")!;
    }
    public object? AdjustSpeed(double? speed = null) => Call<object?>("AdjustSpeed", [speed])!;
    public object? AdjustWeight(double? weight = null, double? fade = null) => Call<object?>("AdjustWeight", [weight, fade])!;
    public object? GetMarkerReachedSignal(string name) => Call<object?>("GetMarkerReachedSignal", [name])!;
    public object? GetParameter(string arg1) => Call<object?>("GetParameter", [arg1])!;
    public object? GetParameterDefaults() => Call<object?>("GetParameterDefaults", [])!;
    public object? GetTimeOfKeyframe(string name) => Call<object?>("GetTimeOfKeyframe", [name])!;
    public object? Play(double? fade = null, double? weight = null, double? speed = null) => Call<object?>("Play", [fade, weight, speed])!;
    public object? SetParameter(string name) => Call<object?>("SetParameter", [name])!;
    public object? Stop(double? arg1 = null) => Call<object?>("Stop", [arg1])!;
}

public partial class Animator : Instance
{
    protected internal Animator(Handle handle) : base(handle) { }
    public Animator() : base(Create("Animator")) { }
    public Animator(Instance? parent) : base(Create("Animator")) => Parent = parent!;
    public bool EvaluationThrottled
    {
        get => Get<bool>("EvaluationThrottled")!;
        set => Set("EvaluationThrottled", value);
    }
    public object? MeshPart
    {
        get => Get<object?>("MeshPart")!;
        set => Set("MeshPart", value);
    }
    public bool PreferLodEnabled
    {
        get => Get<bool>("PreferLodEnabled")!;
        set => Set("PreferLodEnabled", value);
    }
    public Signal AnimationPlayed
    {
        get => Get<Signal>("AnimationPlayed")!;
    }
    public object? GetPlayingAnimationTracks() => Call<object?>("GetPlayingAnimationTracks", [])!;
    public object? GetTrackByAnimationId(string id) => Call<object?>("GetTrackByAnimationId", [id])!;
    public object? LoadAnimation() => Call<object?>("LoadAnimation", [])!;
    public object? StepAnimations(double dt) => Call<object?>("StepAnimations", [dt])!;
}

public partial class AntiAliasingEffect : LightingEffect
{
    protected internal AntiAliasingEffect(Handle handle) : base(handle) { }
    public AntiAliasingEffect() : base(Create("AntiAliasingEffect")) { }
    public AntiAliasingEffect(Instance? parent) : base(Create("AntiAliasingEffect")) => Parent = parent!;
}

public partial class PartAdornment : Adorn
{
    protected internal PartAdornment(Handle handle) : base(handle) { }
}

public partial class ArcHandles : PartAdornment
{
    protected internal ArcHandles(Handle handle) : base(handle) { }
    public ArcHandles() : base(Create("ArcHandles")) { }
    public ArcHandles(Instance? parent) : base(Create("ArcHandles")) => Parent = parent!;
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public object? Axes
    {
        get => Get<object?>("Axes")!;
        set => Set("Axes", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Dragging
    {
        get => Get<bool>("Dragging")!;
        set => Set("Dragging", value);
    }
    public bool Hovered
    {
        get => Get<bool>("Hovered")!;
        set => Set("Hovered", value);
    }
    public double Snap
    {
        get => Get<double>("Snap")!;
        set => Set("Snap", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
    public Signal MouseButton1Down
    {
        get => Get<Signal>("MouseButton1Down")!;
    }
    public Signal MouseButton1Up
    {
        get => Get<Signal>("MouseButton1Up")!;
    }
    public Signal MouseDrag
    {
        get => Get<Signal>("MouseDrag")!;
    }
    public object? HitTest(params object?[] arguments) => Call<object?>("HitTest", arguments)!;
}

public partial class AsepriteService : Service
{
    protected internal AsepriteService(Handle handle) : base(handle) { }
    public object? CreateImage(params object?[] arguments) => Call<object?>("CreateImage", arguments)!;
    public object? CreateImageLabel(params object?[] arguments) => Call<object?>("CreateImageLabel", arguments)!;
    public object? CreateImageLabels(params object?[] arguments) => Call<object?>("CreateImageLabels", arguments)!;
    public object? GetInfo(params object?[] arguments) => Call<object?>("GetInfo", arguments)!;
}

public partial class AssetService : Service
{
    protected internal AssetService(Handle handle) : base(handle) { }
    public object? CreateEditableImage(params object?[] arguments) => Call<object?>("CreateEditableImage", arguments)!;
    public object? CreateEditableMesh() => Call<object?>("CreateEditableMesh", [])!;
    public object? CreateEditableSound(params object?[] arguments) => Call<object?>("CreateEditableSound", arguments)!;
    public object? CreateImage(params object?[] arguments) => Call<object?>("CreateImage", arguments)!;
    public Task<object?> CreateImageAsync(object? uri = null) => CallAsync<object?>("CreateImageAsync", [uri]);
    public Task<object?> CreateSurfaceAppearanceAsync() => CallAsync<object?>("CreateSurfaceAppearanceAsync", []);
    public object? ImportFile(string message) => Call<object?>("ImportFile", [message])!;
}

public partial class Atmosphere : LightingEffect
{
    protected internal Atmosphere(Handle handle) : base(handle) { }
    public Atmosphere() : base(Create("Atmosphere")) { }
    public Atmosphere(Instance? parent) : base(Create("Atmosphere")) => Parent = parent!;
}

public partial class Attachment : Instance
{
    protected internal Attachment(Handle handle) : base(handle) { }
    public Attachment() : base(Create("Attachment")) { }
    public Attachment(Instance? parent) : base(Create("Attachment")) => Parent = parent!;
    public Vector3 Axis
    {
        get => Get<Vector3>("Axis")!;
        set => Set("Axis", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Vector3 Orientation
    {
        get => Get<Vector3>("Orientation")!;
        set => Set("Orientation", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public Vector3 SecondaryAxis
    {
        get => Get<Vector3>("SecondaryAxis")!;
        set => Set("SecondaryAxis", value);
    }
    public Vector3 WorldAxis
    {
        get => Get<Vector3>("WorldAxis")!;
        set => Set("WorldAxis", value);
    }
    public CFrame WorldCFrame
    {
        get => Get<CFrame>("WorldCFrame")!;
        set => Set("WorldCFrame", value);
    }
    public Vector3 WorldOrientation
    {
        get => Get<Vector3>("WorldOrientation")!;
        set => Set("WorldOrientation", value);
    }
    public Vector3 WorldPosition
    {
        get => Get<Vector3>("WorldPosition")!;
        set => Set("WorldPosition", value);
    }
    public Vector3 WorldSecondaryAxis
    {
        get => Get<Vector3>("WorldSecondaryAxis")!;
        set => Set("WorldSecondaryAxis", value);
    }
    public object? GetConstraints(params object?[] arguments) => Call<object?>("GetConstraints", arguments)!;
}

public partial class GuiBase : Instance
{
    protected internal GuiBase(Handle handle) : base(handle) { }
}

public partial class GuiBase2d : GuiBase
{
    protected internal GuiBase2d(Handle handle) : base(handle) { }
}

public partial class GuiObject : GuiBase2d
{
    protected internal GuiObject(Handle handle) : base(handle) { }
    public GuiObject() : base(Create("GuiObject")) { }
    public GuiObject(Instance? parent) : base(Create("GuiObject")) => Parent = parent!;
    public Vector2 AbsolutePosition
    {
        get => Get<Vector2>("AbsolutePosition")!;
        set => Set("AbsolutePosition", value);
    }
    public Vector2 AbsoluteSize
    {
        get => Get<Vector2>("AbsoluteSize")!;
        set => Set("AbsoluteSize", value);
    }
    public string AccessibilityHint
    {
        get => Get<string>("AccessibilityHint")!;
        set => Set("AccessibilityHint", value);
    }
    public string AccessibilityLabel
    {
        get => Get<string>("AccessibilityLabel")!;
        set => Set("AccessibilityLabel", value);
    }
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public Vector2 AnchorPoint
    {
        get => Get<Vector2>("AnchorPoint")!;
        set => Set("AnchorPoint", value);
    }
    public bool AutoLocalize
    {
        get => Get<bool>("AutoLocalize")!;
        set => Set("AutoLocalize", value);
    }
    public object? AutomaticSize
    {
        get => Get<object?>("AutomaticSize")!;
        set => Set("AutomaticSize", value);
    }
    public Color3 BackgroundColor3
    {
        get => Get<Color3>("BackgroundColor3")!;
        set => Set("BackgroundColor3", value);
    }
    public double BackgroundTransparency
    {
        get => Get<double>("BackgroundTransparency")!;
        set => Set("BackgroundTransparency", value);
    }
    public Color3 BorderColor3
    {
        get => Get<Color3>("BorderColor3")!;
        set => Set("BorderColor3", value);
    }
    public object? BorderMode
    {
        get => Get<object?>("BorderMode")!;
        set => Set("BorderMode", value);
    }
    public double BorderSizePixel
    {
        get => Get<double>("BorderSizePixel")!;
        set => Set("BorderSizePixel", value);
    }
    public bool ClipsDescendants
    {
        get => Get<bool>("ClipsDescendants")!;
        set => Set("ClipsDescendants", value);
    }
    public bool Draggable
    {
        get => Get<bool>("Draggable")!;
        set => Set("Draggable", value);
    }
    public object? GuiState
    {
        get => Get<object?>("GuiState")!;
        set => Set("GuiState", value);
    }
    public bool HasNativeInput
    {
        get => Get<bool>("HasNativeInput")!;
        set => Set("HasNativeInput", value);
    }
    public bool InputSink
    {
        get => Get<bool>("InputSink")!;
        set => Set("InputSink", value);
    }
    public bool Interactable
    {
        get => Get<bool>("Interactable")!;
        set => Set("Interactable", value);
    }
    public double LayoutOrder
    {
        get => Get<double>("LayoutOrder")!;
        set => Set("LayoutOrder", value);
    }
    public bool Localize
    {
        get => Get<bool>("Localize")!;
        set => Set("Localize", value);
    }
    public string MouseCursor
    {
        get => Get<string>("MouseCursor")!;
        set => Set("MouseCursor", value);
    }
    public UDim2 Position
    {
        get => Get<UDim2>("Position")!;
        set => Set("Position", value);
    }
    public double Rotation
    {
        get => Get<double>("Rotation")!;
        set => Set("Rotation", value);
    }
    public bool Selectable
    {
        get => Get<bool>("Selectable")!;
        set => Set("Selectable", value);
    }
    public object? SelectionBehavior
    {
        get => Get<object?>("SelectionBehavior")!;
        set => Set("SelectionBehavior", value);
    }
    public bool SelectionGroup
    {
        get => Get<bool>("SelectionGroup")!;
        set => Set("SelectionGroup", value);
    }
    public Instance SelectionImageObject
    {
        get => Get<Instance>("SelectionImageObject")!;
        set => Set("SelectionImageObject", value);
    }
    public double SelectionOrder
    {
        get => Get<double>("SelectionOrder")!;
        set => Set("SelectionOrder", value);
    }
    public Enum.InputSink Sink
    {
        get => Get<Enum.InputSink>("Sink")!;
        set => Set("Sink", value);
    }
    public UDim2 Size
    {
        get => Get<UDim2>("Size")!;
        set => Set("Size", value);
    }
    public object? SizeConstraint
    {
        get => Get<object?>("SizeConstraint")!;
        set => Set("SizeConstraint", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
    public Signal InputBegan
    {
        get => Get<Signal>("InputBegan")!;
    }
    public Signal InputChanged
    {
        get => Get<Signal>("InputChanged")!;
    }
    public Signal InputEnded
    {
        get => Get<Signal>("InputEnded")!;
    }
    public Signal MouseEnter
    {
        get => Get<Signal>("MouseEnter")!;
    }
    public Signal MouseLeave
    {
        get => Get<Signal>("MouseLeave")!;
    }
    public Signal MouseMoved
    {
        get => Get<Signal>("MouseMoved")!;
    }
    public Signal MouseWheelBackward
    {
        get => Get<Signal>("MouseWheelBackward")!;
    }
    public Signal MouseWheelForward
    {
        get => Get<Signal>("MouseWheelForward")!;
    }
    public Signal SelectionGained
    {
        get => Get<Signal>("SelectionGained")!;
    }
    public Signal SelectionLost
    {
        get => Get<Signal>("SelectionLost")!;
    }
    /// <summary>Checks whether the GuiObject contains a point.</summary>
    public bool ContainsPoint(double x, double y) => Call<bool>("ContainsPoint", [x, y])!;
}

public partial class WorldObject2D : GuiObject
{
    protected internal WorldObject2D(Handle handle) : base(handle) { }
}

public partial class Attachment2D : WorldObject2D
{
    protected internal Attachment2D(Handle handle) : base(handle) { }
    public Attachment2D() : base(Create("Attachment2D")) { }
    public Attachment2D(Instance? parent) : base(Create("Attachment2D")) => Parent = parent!;
}

public partial class AudioAnalyzer : Instance
{
    protected internal AudioAnalyzer(Handle handle) : base(handle) { }
    public AudioAnalyzer() : base(Create("AudioAnalyzer")) { }
    public AudioAnalyzer(Instance? parent) : base(Create("AudioAnalyzer")) => Parent = parent!;
}

public partial class AudioChorus : Instance
{
    protected internal AudioChorus(Handle handle) : base(handle) { }
    public AudioChorus() : base(Create("AudioChorus")) { }
    public AudioChorus(Instance? parent) : base(Create("AudioChorus")) => Parent = parent!;
}

public partial class AudioCompressor : Instance
{
    protected internal AudioCompressor(Handle handle) : base(handle) { }
    public AudioCompressor() : base(Create("AudioCompressor")) { }
    public AudioCompressor(Instance? parent) : base(Create("AudioCompressor")) => Parent = parent!;
}

public partial class AudioDeviceInput : Instance
{
    protected internal AudioDeviceInput(Handle handle) : base(handle) { }
    public AudioDeviceInput() : base(Create("AudioDeviceInput")) { }
    public AudioDeviceInput(Instance? parent) : base(Create("AudioDeviceInput")) => Parent = parent!;
}

public partial class AudioDeviceOutput : Instance
{
    protected internal AudioDeviceOutput(Handle handle) : base(handle) { }
    public AudioDeviceOutput() : base(Create("AudioDeviceOutput")) { }
    public AudioDeviceOutput(Instance? parent) : base(Create("AudioDeviceOutput")) => Parent = parent!;
}

public partial class AudioDistortion : Instance
{
    protected internal AudioDistortion(Handle handle) : base(handle) { }
    public AudioDistortion() : base(Create("AudioDistortion")) { }
    public AudioDistortion(Instance? parent) : base(Create("AudioDistortion")) => Parent = parent!;
}

public partial class AudioEcho : Instance
{
    protected internal AudioEcho(Handle handle) : base(handle) { }
    public AudioEcho() : base(Create("AudioEcho")) { }
    public AudioEcho(Instance? parent) : base(Create("AudioEcho")) => Parent = parent!;
}

public partial class AudioEmitter : Instance
{
    protected internal AudioEmitter(Handle handle) : base(handle) { }
    public AudioEmitter() : base(Create("AudioEmitter")) { }
    public AudioEmitter(Instance? parent) : base(Create("AudioEmitter")) => Parent = parent!;
}

public partial class AudioEqualizer : Instance
{
    protected internal AudioEqualizer(Handle handle) : base(handle) { }
    public AudioEqualizer() : base(Create("AudioEqualizer")) { }
    public AudioEqualizer(Instance? parent) : base(Create("AudioEqualizer")) => Parent = parent!;
}

public partial class AudioFader : Instance
{
    protected internal AudioFader(Handle handle) : base(handle) { }
    public AudioFader() : base(Create("AudioFader")) { }
    public AudioFader(Instance? parent) : base(Create("AudioFader")) => Parent = parent!;
}

public partial class AudioFilter : Instance
{
    protected internal AudioFilter(Handle handle) : base(handle) { }
    public AudioFilter() : base(Create("AudioFilter")) { }
    public AudioFilter(Instance? parent) : base(Create("AudioFilter")) => Parent = parent!;
}

public partial class AudioFlanger : Instance
{
    protected internal AudioFlanger(Handle handle) : base(handle) { }
    public AudioFlanger() : base(Create("AudioFlanger")) { }
    public AudioFlanger(Instance? parent) : base(Create("AudioFlanger")) => Parent = parent!;
}

public partial class AudioGate : Instance
{
    protected internal AudioGate(Handle handle) : base(handle) { }
    public AudioGate() : base(Create("AudioGate")) { }
    public AudioGate(Instance? parent) : base(Create("AudioGate")) => Parent = parent!;
}

public partial class AudioLimiter : Instance
{
    protected internal AudioLimiter(Handle handle) : base(handle) { }
    public AudioLimiter() : base(Create("AudioLimiter")) { }
    public AudioLimiter(Instance? parent) : base(Create("AudioLimiter")) => Parent = parent!;
}

public partial class AudioListener : Instance
{
    protected internal AudioListener(Handle handle) : base(handle) { }
    public AudioListener() : base(Create("AudioListener")) { }
    public AudioListener(Instance? parent) : base(Create("AudioListener")) => Parent = parent!;
}

public partial class AudioPitchShifter : Instance
{
    protected internal AudioPitchShifter(Handle handle) : base(handle) { }
    public AudioPitchShifter() : base(Create("AudioPitchShifter")) { }
    public AudioPitchShifter(Instance? parent) : base(Create("AudioPitchShifter")) => Parent = parent!;
}

public partial class AudioPlayer : Instance
{
    protected internal AudioPlayer(Handle handle) : base(handle) { }
    public AudioPlayer() : base(Create("AudioPlayer")) { }
    public AudioPlayer(Instance? parent) : base(Create("AudioPlayer")) => Parent = parent!;
}

public partial class AudioReverb : Instance
{
    protected internal AudioReverb(Handle handle) : base(handle) { }
    public AudioReverb() : base(Create("AudioReverb")) { }
    public AudioReverb(Instance? parent) : base(Create("AudioReverb")) => Parent = parent!;
}

public partial class AudioTremolo : Instance
{
    protected internal AudioTremolo(Handle handle) : base(handle) { }
    public AudioTremolo() : base(Create("AudioTremolo")) { }
    public AudioTremolo(Instance? parent) : base(Create("AudioTremolo")) => Parent = parent!;
}

public partial class AutoExposureEffect : LightingEffect
{
    protected internal AutoExposureEffect(Handle handle) : base(handle) { }
    public AutoExposureEffect() : base(Create("AutoExposureEffect")) { }
    public AutoExposureEffect(Instance? parent) : base(Create("AutoExposureEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class Backpack : Instance
{
    protected internal Backpack(Handle handle) : base(handle) { }
}

public partial class BallSocketConstraint : Constraint
{
    protected internal BallSocketConstraint(Handle handle) : base(handle) { }
    public BallSocketConstraint() : base(Create("BallSocketConstraint")) { }
    public BallSocketConstraint(Instance? parent) : base(Create("BallSocketConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class BasePart : Instance
{
    protected internal BasePart(Handle handle) : base(handle) { }
    public bool Anchored
    {
        get => Get<bool>("Anchored")!;
        set => Set("Anchored", value);
    }
    public Vector3 AssemblyAngularVelocity
    {
        get => Get<Vector3>("AssemblyAngularVelocity")!;
        set => Set("AssemblyAngularVelocity", value);
    }
    public Vector3 AssemblyLinearVelocity
    {
        get => Get<Vector3>("AssemblyLinearVelocity")!;
        set => Set("AssemblyLinearVelocity", value);
    }
    public bool AudioCanCollide
    {
        get => Get<bool>("AudioCanCollide")!;
        set => Set("AudioCanCollide", value);
    }
    public double BackParamA
    {
        get => Get<double>("BackParamA")!;
        set => Set("BackParamA", value);
    }
    public double BackParamB
    {
        get => Get<double>("BackParamB")!;
        set => Set("BackParamB", value);
    }
    public object? BackSurface
    {
        get => Get<object?>("BackSurface")!;
        set => Set("BackSurface", value);
    }
    public Enum.InputType BackSurfaceInput
    {
        get => Get<Enum.InputType>("BackSurfaceInput")!;
        set => Set("BackSurfaceInput", value);
    }
    public double BottomParamA
    {
        get => Get<double>("BottomParamA")!;
        set => Set("BottomParamA", value);
    }
    public double BottomParamB
    {
        get => Get<double>("BottomParamB")!;
        set => Set("BottomParamB", value);
    }
    public object? BottomSurface
    {
        get => Get<object?>("BottomSurface")!;
        set => Set("BottomSurface", value);
    }
    public Enum.InputType BottomSurfaceInput
    {
        get => Get<Enum.InputType>("BottomSurfaceInput")!;
        set => Set("BottomSurfaceInput", value);
    }
    public BrickColor BrickColor
    {
        get => Get<BrickColor>("BrickColor")!;
        set => Set("BrickColor", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public bool CanCollide
    {
        get => Get<bool>("CanCollide")!;
        set => Set("CanCollide", value);
    }
    public bool CanQuery
    {
        get => Get<bool>("CanQuery")!;
        set => Set("CanQuery", value);
    }
    public bool CanTouch
    {
        get => Get<bool>("CanTouch")!;
        set => Set("CanTouch", value);
    }
    public bool CastShadow
    {
        get => Get<bool>("CastShadow")!;
        set => Set("CastShadow", value);
    }
    public string CollisionGroup
    {
        get => Get<string>("CollisionGroup")!;
        set => Set("CollisionGroup", value);
    }
    public double CollisionGroupId
    {
        get => Get<double>("CollisionGroupId")!;
        set => Set("CollisionGroupId", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public object? CurrentPhysicalProperties
    {
        get => Get<object?>("CurrentPhysicalProperties")!;
        set => Set("CurrentPhysicalProperties", value);
    }
    public object? CustomPhysicalProperties
    {
        get => Get<object?>("CustomPhysicalProperties")!;
        set => Set("CustomPhysicalProperties", value);
    }
    public bool Disabled
    {
        get => Get<bool>("Disabled")!;
        set => Set("Disabled", value);
    }
    public bool EnableFluidForces
    {
        get => Get<bool>("EnableFluidForces")!;
        set => Set("EnableFluidForces", value);
    }
    public double FrontParamA
    {
        get => Get<double>("FrontParamA")!;
        set => Set("FrontParamA", value);
    }
    public double FrontParamB
    {
        get => Get<double>("FrontParamB")!;
        set => Set("FrontParamB", value);
    }
    public object? FrontSurface
    {
        get => Get<object?>("FrontSurface")!;
        set => Set("FrontSurface", value);
    }
    public Enum.InputType FrontSurfaceInput
    {
        get => Get<Enum.InputType>("FrontSurfaceInput")!;
        set => Set("FrontSurfaceInput", value);
    }
    public object? Gravity
    {
        get => Get<object?>("Gravity")!;
        set => Set("Gravity", value);
    }
    public double LeftParamA
    {
        get => Get<double>("LeftParamA")!;
        set => Set("LeftParamA", value);
    }
    public double LeftParamB
    {
        get => Get<double>("LeftParamB")!;
        set => Set("LeftParamB", value);
    }
    public object? LeftSurface
    {
        get => Get<object?>("LeftSurface")!;
        set => Set("LeftSurface", value);
    }
    public Enum.InputType LeftSurfaceInput
    {
        get => Get<Enum.InputType>("LeftSurfaceInput")!;
        set => Set("LeftSurfaceInput", value);
    }
    public bool Locked
    {
        get => Get<bool>("Locked")!;
        set => Set("Locked", value);
    }
    public object? Mass
    {
        get => Get<object?>("Mass")!;
        set => Set("Mass", value);
    }
    public bool Massless
    {
        get => Get<bool>("Massless")!;
        set => Set("Massless", value);
    }
    public Enum.Material Material
    {
        get => Get<Enum.Material>("Material")!;
        set => Set("Material", value);
    }
    public string MaterialVariant
    {
        get => Get<string>("MaterialVariant")!;
        set => Set("MaterialVariant", value);
    }
    public string MaterialVariantSerialized
    {
        get => Get<string>("MaterialVariantSerialized")!;
        set => Set("MaterialVariantSerialized", value);
    }
    public object? PivotOffset
    {
        get => Get<object?>("PivotOffset")!;
        set => Set("PivotOffset", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Reflectance
    {
        get => Get<double>("Reflectance")!;
        set => Set("Reflectance", value);
    }
    public double RightParamA
    {
        get => Get<double>("RightParamA")!;
        set => Set("RightParamA", value);
    }
    public double RightParamB
    {
        get => Get<double>("RightParamB")!;
        set => Set("RightParamB", value);
    }
    public object? RightSurface
    {
        get => Get<object?>("RightSurface")!;
        set => Set("RightSurface", value);
    }
    public Enum.InputType RightSurfaceInput
    {
        get => Get<Enum.InputType>("RightSurfaceInput")!;
        set => Set("RightSurfaceInput", value);
    }
    public double RootPriority
    {
        get => Get<double>("RootPriority")!;
        set => Set("RootPriority", value);
    }
    public Vector3 RotVelocity
    {
        get => Get<Vector3>("RotVelocity")!;
        set => Set("RotVelocity", value);
    }
    public Enum.PartType Shape
    {
        get => Get<Enum.PartType>("Shape")!;
        set => Set("Shape", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
    public double TopParamA
    {
        get => Get<double>("TopParamA")!;
        set => Set("TopParamA", value);
    }
    public double TopParamB
    {
        get => Get<double>("TopParamB")!;
        set => Set("TopParamB", value);
    }
    public object? TopSurface
    {
        get => Get<object?>("TopSurface")!;
        set => Set("TopSurface", value);
    }
    public Enum.InputType TopSurfaceInput
    {
        get => Get<Enum.InputType>("TopSurfaceInput")!;
        set => Set("TopSurfaceInput", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public Vector3 Velocity
    {
        get => Get<Vector3>("Velocity")!;
        set => Set("Velocity", value);
    }
    public Enum.FormFactor formFactorRaw
    {
        get => Get<Enum.FormFactor>("formFactorRaw")!;
        set => Set("formFactorRaw", value);
    }
    public Signal CollisionBegan
    {
        get => Get<Signal>("CollisionBegan")!;
    }
    public Signal CollisionEnded
    {
        get => Get<Signal>("CollisionEnded")!;
    }
    public Signal OwnershipChanged
    {
        get => Get<Signal>("OwnershipChanged")!;
    }
    public Signal TouchEnded
    {
        get => Get<Signal>("TouchEnded")!;
    }
    public Signal Touched
    {
        get => Get<Signal>("Touched")!;
    }
    public object? ApplyAngularImpulse(params object?[] arguments) => Call<object?>("ApplyAngularImpulse", arguments)!;
    public object? ApplyImpulse(params object?[] arguments) => Call<object?>("ApplyImpulse", arguments)!;
    public object? ApplyImpulseAtPosition(params object?[] arguments) => Call<object?>("ApplyImpulseAtPosition", arguments)!;
    public object? CanCollideWith(params object?[] arguments) => Call<object?>("CanCollideWith", arguments)!;
    public object? CanSetNetworkOwnership(params object?[] arguments) => Call<object?>("CanSetNetworkOwnership", arguments)!;
    public object? GetConnectedParts(params object?[] arguments) => Call<object?>("GetConnectedParts", arguments)!;
    public object? GetJoints(params object?[] arguments) => Call<object?>("GetJoints", arguments)!;
    public object? GetMass(params object?[] arguments) => Call<object?>("GetMass", arguments)!;
    public object? GetNetworkOwner(params object?[] arguments) => Call<object?>("GetNetworkOwner", arguments)!;
    public object? GetNoCollisionConstraints(params object?[] arguments) => Call<object?>("GetNoCollisionConstraints", arguments)!;
    public object? GetPivot(params object?[] arguments) => Call<object?>("GetPivot", arguments)!;
    public object? GetVelocityAtPosition(params object?[] arguments) => Call<object?>("GetVelocityAtPosition", arguments)!;
    public Task<object?> IntersectAsync(params object?[] arguments) => CallAsync<object?>("IntersectAsync", arguments);
    public object? IsGrounded(params object?[] arguments) => Call<object?>("IsGrounded", arguments)!;
    public object? PivotTo(params object?[] arguments) => Call<object?>("PivotTo", arguments)!;
    public object? SetNetworkOwner(params object?[] arguments) => Call<object?>("SetNetworkOwner", arguments)!;
    public object? SetNetworkOwnershipAuto(params object?[] arguments) => Call<object?>("SetNetworkOwnershipAuto", arguments)!;
    public Task<object?> SubtractAsync(params object?[] arguments) => CallAsync<object?>("SubtractAsync", arguments);
    public Task<object?> UnionAsync(params object?[] arguments) => CallAsync<object?>("UnionAsync", arguments);
}

public partial class BasePlayerGui : Instance
{
    protected internal BasePlayerGui(Handle handle) : base(handle) { }
}

public partial class BaseScript : Instance
{
    protected internal BaseScript(Handle handle) : base(handle) { }
    public string LinkedSource
    {
        get => Get<string>("LinkedSource")!;
        set => Set("LinkedSource", value);
    }
    public string ScriptGuid
    {
        get => Get<string>("ScriptGuid")!;
        set => Set("ScriptGuid", value);
    }
}

public partial class Beam : Instance
{
    protected internal Beam(Handle handle) : base(handle) { }
    public Beam() : base(Create("Beam")) { }
    public Beam(Instance? parent) : base(Create("Beam")) => Parent = parent!;
    public object? Attachment0
    {
        get => Get<object?>("Attachment0")!;
        set => Set("Attachment0", value);
    }
    public object? Attachment1
    {
        get => Get<object?>("Attachment1")!;
        set => Set("Attachment1", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public ColorSequence Color
    {
        get => Get<ColorSequence>("Color")!;
        set => Set("Color", value);
    }
    public double CurveSize0
    {
        get => Get<double>("CurveSize0")!;
        set => Set("CurveSize0", value);
    }
    public double CurveSize1
    {
        get => Get<double>("CurveSize1")!;
        set => Set("CurveSize1", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FaceCamera
    {
        get => Get<bool>("FaceCamera")!;
        set => Set("FaceCamera", value);
    }
    public double LightEmission
    {
        get => Get<double>("LightEmission")!;
        set => Set("LightEmission", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public double LocalTransparencyModifier
    {
        get => Get<double>("LocalTransparencyModifier")!;
        set => Set("LocalTransparencyModifier", value);
    }
    public double Segments
    {
        get => Get<double>("Segments")!;
        set => Set("Segments", value);
    }
    public string Texture
    {
        get => Get<string>("Texture")!;
        set => Set("Texture", value);
    }
    public string TextureContent
    {
        get => Get<string>("TextureContent")!;
        set => Set("TextureContent", value);
    }
    public double TextureLength
    {
        get => Get<double>("TextureLength")!;
        set => Set("TextureLength", value);
    }
    public object? TextureMode
    {
        get => Get<object?>("TextureMode")!;
        set => Set("TextureMode", value);
    }
    public double TextureSpeed
    {
        get => Get<double>("TextureSpeed")!;
        set => Set("TextureSpeed", value);
    }
    public NumberSequence Transparency
    {
        get => Get<NumberSequence>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double Width0
    {
        get => Get<double>("Width0")!;
        set => Set("Width0", value);
    }
    public double Width1
    {
        get => Get<double>("Width1")!;
        set => Set("Width1", value);
    }
    public double ZOffset
    {
        get => Get<double>("ZOffset")!;
        set => Set("ZOffset", value);
    }
    public object? SetTextureOffset(params object?[] arguments) => Call<object?>("SetTextureOffset", arguments)!;
}

public partial class LayerCollector : GuiBase2d
{
    protected internal LayerCollector(Handle handle) : base(handle) { }
}

public partial class BillboardGui : LayerCollector
{
    protected internal BillboardGui(Handle handle) : base(handle) { }
    public BillboardGui() : base(Create("BillboardGui")) { }
    public BillboardGui(Instance? parent) : base(Create("BillboardGui")) => Parent = parent!;
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public bool AlwaysOnTop
    {
        get => Get<bool>("AlwaysOnTop")!;
        set => Set("AlwaysOnTop", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public bool ClipsDescendants
    {
        get => Get<bool>("ClipsDescendants")!;
        set => Set("ClipsDescendants", value);
    }
    public double CurrentDistance
    {
        get => Get<double>("CurrentDistance")!;
        set => Set("CurrentDistance", value);
    }
    public double DistanceLowerLimit
    {
        get => Get<double>("DistanceLowerLimit")!;
        set => Set("DistanceLowerLimit", value);
    }
    public double DistanceStep
    {
        get => Get<double>("DistanceStep")!;
        set => Set("DistanceStep", value);
    }
    public double DistanceUpperLimit
    {
        get => Get<double>("DistanceUpperLimit")!;
        set => Set("DistanceUpperLimit", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public Vector3 ExtentsOffset
    {
        get => Get<Vector3>("ExtentsOffset")!;
        set => Set("ExtentsOffset", value);
    }
    public Vector3 ExtentsOffsetWorldSpace
    {
        get => Get<Vector3>("ExtentsOffsetWorldSpace")!;
        set => Set("ExtentsOffsetWorldSpace", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public double MaxDistance
    {
        get => Get<double>("MaxDistance")!;
        set => Set("MaxDistance", value);
    }
    public object? PlayerToHideFrom
    {
        get => Get<object?>("PlayerToHideFrom")!;
        set => Set("PlayerToHideFrom", value);
    }
    public bool RenderOnTop
    {
        get => Get<bool>("RenderOnTop")!;
        set => Set("RenderOnTop", value);
    }
    public UDim2 Size
    {
        get => Get<UDim2>("Size")!;
        set => Set("Size", value);
    }
    public Vector2 SizeOffset
    {
        get => Get<Vector2>("SizeOffset")!;
        set => Set("SizeOffset", value);
    }
    public Vector3 StudsOffset
    {
        get => Get<Vector3>("StudsOffset")!;
        set => Set("StudsOffset", value);
    }
    public Vector3 StudsOffsetWorldSpace
    {
        get => Get<Vector3>("StudsOffsetWorldSpace")!;
        set => Set("StudsOffsetWorldSpace", value);
    }
}

public partial class BindableEvent : Instance
{
    protected internal BindableEvent(Handle handle) : base(handle) { }
    public BindableEvent() : base(Create("BindableEvent")) { }
    public BindableEvent(Instance? parent) : base(Create("BindableEvent")) => Parent = parent!;
    public Signal Event
    {
        get => Get<Signal>("Event")!;
    }
    public object? Fire(params object?[] arguments) => Call<object?>("Fire", arguments)!;
}

public partial class BindableFunction : Instance
{
    protected internal BindableFunction(Handle handle) : base(handle) { }
    public BindableFunction() : base(Create("BindableFunction")) { }
    public BindableFunction(Instance? parent) : base(Create("BindableFunction")) => Parent = parent!;
    public Signal Event
    {
        get => Get<Signal>("Event")!;
    }
    public Delegate? OnInvoke
    {
        set => Set("OnInvoke", value);
    }
    public object? Invoke_(params object?[] arguments) => Call<object?>("Invoke", arguments)!;
}

public partial class BloomEffect : LightingEffect
{
    protected internal BloomEffect(Handle handle) : base(handle) { }
    public BloomEffect() : base(Create("BloomEffect")) { }
    public BloomEffect(Instance? parent) : base(Create("BloomEffect")) => Parent = parent!;
    public object? LensFlare
    {
        get => Get<object?>("LensFlare")!;
        set => Set("LensFlare", value);
    }
    public object? Size
    {
        get => Get<object?>("Size")!;
        set => Set("Size", value);
    }
    public object? Threshold
    {
        get => Get<object?>("Threshold")!;
        set => Set("Threshold", value);
    }
}

public partial class BlurEffect : LightingEffect
{
    protected internal BlurEffect(Handle handle) : base(handle) { }
    public BlurEffect() : base(Create("BlurEffect")) { }
    public BlurEffect(Instance? parent) : base(Create("BlurEffect")) => Parent = parent!;
    public object? Size
    {
        get => Get<object?>("Size")!;
        set => Set("Size", value);
    }
}

public partial class BlurImageFilter : Instance
{
    protected internal BlurImageFilter(Handle handle) : base(handle) { }
    public BlurImageFilter() : base(Create("BlurImageFilter")) { }
    public BlurImageFilter(Instance? parent) : base(Create("BlurImageFilter")) => Parent = parent!;
    public UDim BlurRadius
    {
        get => Get<UDim>("BlurRadius")!;
        set => Set("BlurRadius", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class BodyMover : Instance
{
    protected internal BodyMover(Handle handle) : base(handle) { }
}

public partial class BodyGyro : BodyMover
{
    protected internal BodyGyro(Handle handle) : base(handle) { }
    public BodyGyro() : base(Create("BodyGyro")) { }
    public BodyGyro(Instance? parent) : base(Create("BodyGyro")) => Parent = parent!;
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public double D
    {
        get => Get<double>("D")!;
        set => Set("D", value);
    }
    public Vector3 MaxTorque
    {
        get => Get<Vector3>("MaxTorque")!;
        set => Set("MaxTorque", value);
    }
    public double P
    {
        get => Get<double>("P")!;
        set => Set("P", value);
    }
    public CFrame cframe
    {
        get => Get<CFrame>("cframe")!;
        set => Set("cframe", value);
    }
}

public partial class BodyPosition : BodyMover
{
    protected internal BodyPosition(Handle handle) : base(handle) { }
    public BodyPosition() : base(Create("BodyPosition")) { }
    public BodyPosition(Instance? parent) : base(Create("BodyPosition")) => Parent = parent!;
    public double D
    {
        get => Get<double>("D")!;
        set => Set("D", value);
    }
    public Vector3 MaxForce
    {
        get => Get<Vector3>("MaxForce")!;
        set => Set("MaxForce", value);
    }
    public double P
    {
        get => Get<double>("P")!;
        set => Set("P", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public Signal ReachedTarget
    {
        get => Get<Signal>("ReachedTarget")!;
    }
    public object? GetLastForce() => Call<object?>("GetLastForce", [])!;
    public object? lastForce() => Call<object?>("lastForce", [])!;
}

public partial class BoneAttachment : Attachment
{
    protected internal BoneAttachment(Handle handle) : base(handle) { }
    public BoneAttachment() : base(Create("BoneAttachment")) { }
    public BoneAttachment(Instance? parent) : base(Create("BoneAttachment")) => Parent = parent!;
    public new object? Axis
    {
        get => Get<object?>("Axis")!;
        set => Set("Axis", value);
    }
    public string BoneName
    {
        get => Get<string>("BoneName")!;
        set => Set("BoneName", value);
    }
    public new object? CFrame
    {
        get => Get<object?>("CFrame")!;
        set => Set("CFrame", value);
    }
    public new object? Orientation
    {
        get => Get<object?>("Orientation")!;
        set => Set("Orientation", value);
    }
    public new object? Position
    {
        get => Get<object?>("Position")!;
        set => Set("Position", value);
    }
    public new object? SecondaryAxis
    {
        get => Get<object?>("SecondaryAxis")!;
        set => Set("SecondaryAxis", value);
    }
    public new object? WorldAxis
    {
        get => Get<object?>("WorldAxis")!;
        set => Set("WorldAxis", value);
    }
    public new object? WorldCFrame
    {
        get => Get<object?>("WorldCFrame")!;
        set => Set("WorldCFrame", value);
    }
    public new object? WorldOrientation
    {
        get => Get<object?>("WorldOrientation")!;
        set => Set("WorldOrientation", value);
    }
    public new object? WorldPosition
    {
        get => Get<object?>("WorldPosition")!;
        set => Set("WorldPosition", value);
    }
    public new object? WorldSecondaryAxis
    {
        get => Get<object?>("WorldSecondaryAxis")!;
        set => Set("WorldSecondaryAxis", value);
    }
}

public partial class ValueBase : Instance
{
    protected internal ValueBase(Handle handle) : base(handle) { }
}

public partial class BoolValue : ValueBase
{
    protected internal BoolValue(Handle handle) : base(handle) { }
    public BoolValue() : base(Create("BoolValue")) { }
    public BoolValue(Instance? parent) : base(Create("BoolValue")) => Parent = parent!;
    public bool Value
    {
        get => Get<bool>("Value")!;
        set => Set("Value", value);
    }
}

public partial class BoxHandleAdornment : ValueBase
{
    protected internal BoxHandleAdornment(Handle handle) : base(handle) { }
    public BoxHandleAdornment() : base(Create("BoxHandleAdornment")) { }
    public BoxHandleAdornment(Instance? parent) : base(Create("BoxHandleAdornment")) => Parent = parent!;
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class BrickColorValue : ValueBase
{
    protected internal BrickColorValue(Handle handle) : base(handle) { }
    public BrickColorValue() : base(Create("BrickColorValue")) { }
    public BrickColorValue(Instance? parent) : base(Create("BrickColorValue")) => Parent = parent!;
    public BrickColor Value
    {
        get => Get<BrickColor>("Value")!;
        set => Set("Value", value);
    }
}

public partial class CFrameValue : ValueBase
{
    protected internal CFrameValue(Handle handle) : base(handle) { }
    public CFrameValue() : base(Create("CFrameValue")) { }
    public CFrameValue(Instance? parent) : base(Create("CFrameValue")) => Parent = parent!;
    public CFrame Value
    {
        get => Get<CFrame>("Value")!;
        set => Set("Value", value);
    }
}

public partial class Camera : Instance
{
    protected internal Camera(Handle handle) : base(handle) { }
    public Camera() : base(Create("Camera")) { }
    public Camera(Instance? parent) : base(Create("Camera")) => Parent = parent!;
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Instance? CameraSubject
    {
        get => Get<Instance?>("CameraSubject")!;
        set => Set("CameraSubject", value);
    }
    public Enum.CameraType CameraType
    {
        get => Get<Enum.CameraType>("CameraType")!;
        set => Set("CameraType", value);
    }
    public double DiagonalFieldOfView
    {
        get => Get<double>("DiagonalFieldOfView")!;
        set => Set("DiagonalFieldOfView", value);
    }
    public double FarPlane
    {
        get => Get<double>("FarPlane")!;
        set => Set("FarPlane", value);
    }
    public double FieldOfView
    {
        get => Get<double>("FieldOfView")!;
        set => Set("FieldOfView", value);
    }
    public object? FieldOfViewMode
    {
        get => Get<object?>("FieldOfViewMode")!;
        set => Set("FieldOfViewMode", value);
    }
    public CFrame Focus
    {
        get => Get<CFrame>("Focus")!;
        set => Set("Focus", value);
    }
    public bool HeadLocked
    {
        get => Get<bool>("HeadLocked")!;
        set => Set("HeadLocked", value);
    }
    public double HeadScale
    {
        get => Get<double>("HeadScale")!;
        set => Set("HeadScale", value);
    }
    public bool InputEnabled
    {
        get => Get<bool>("InputEnabled")!;
        set => Set("InputEnabled", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Enum.OrthographicMode OrthographicMode
    {
        get => Get<Enum.OrthographicMode>("OrthographicMode")!;
        set => Set("OrthographicMode", value);
    }
    public double OrthographicSize
    {
        get => Get<double>("OrthographicSize")!;
        set => Set("OrthographicSize", value);
    }
    public double Pitch
    {
        get => Get<double>("Pitch")!;
        set => Set("Pitch", value);
    }
    public Enum.ProjectionType ProjectionType
    {
        get => Get<Enum.ProjectionType>("ProjectionType")!;
        set => Set("ProjectionType", value);
    }
    public double Sensitivity
    {
        get => Get<double>("Sensitivity")!;
        set => Set("Sensitivity", value);
    }
    public bool VRTiltAndRollEnabled
    {
        get => Get<bool>("VRTiltAndRollEnabled")!;
        set => Set("VRTiltAndRollEnabled", value);
    }
    public double ViewStretch
    {
        get => Get<double>("ViewStretch")!;
        set => Set("ViewStretch", value);
    }
    public Vector2 ViewportSize
    {
        get => Get<Vector2>("ViewportSize")!;
        set => Set("ViewportSize", value);
    }
    public double Yaw
    {
        get => Get<double>("Yaw")!;
        set => Set("Yaw", value);
    }
    public object? FocusedPart(params object?[] arguments) => Call<object?>("FocusedPart", arguments)!;
    public object? FrustumExtentsFarPlaneDistance() => Call<object?>("FrustumExtentsFarPlaneDistance", [])!;
    public object? FrustumExtentsNearPlaneDistance() => Call<object?>("FrustumExtentsNearPlaneDistance", [])!;
    public object? FrustumExtentsSize() => Call<object?>("FrustumExtentsSize", [])!;
    public object? GetFocusedPart() => Call<object?>("GetFocusedPart", [])!;
    public object? GetLargestCutoffDistance() => Call<object?>("GetLargestCutoffDistance", [])!;
    public object? GetRenderCFrame() => Call<object?>("GetRenderCFrame", [])!;
    public object? ProjectLocalPosition() => Call<object?>("ProjectLocalPosition", [])!;
    public object? ScreenPointToRay() => Call<object?>("ScreenPointToRay", [])!;
    public object? ViewportPointToRay() => Call<object?>("ViewportPointToRay", [])!;
    public object? WorldToScreenPoint() => Call<object?>("WorldToScreenPoint", [])!;
    public object? WorldToViewportPoint() => Call<object?>("WorldToViewportPoint", [])!;
}

public partial class Camera2D : WorldObject2D
{
    protected internal Camera2D(Handle handle) : base(handle) { }
    public Camera2D() : base(Create("Camera2D")) { }
    public Camera2D(Instance? parent) : base(Create("Camera2D")) => Parent = parent!;
    public object? CameraSubject
    {
        get => Get<object?>("CameraSubject")!;
        set => Set("CameraSubject", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Zoom
    {
        get => Get<double>("Zoom")!;
        set => Set("Zoom", value);
    }
    public object? ScreenToWorldPoint() => Call<object?>("ScreenToWorldPoint", [])!;
    public object? WorldToScreenPoint() => Call<object?>("WorldToScreenPoint", [])!;
}

public partial class CanvasGroup : GuiObject
{
    protected internal CanvasGroup(Handle handle) : base(handle) { }
    public CanvasGroup() : base(Create("CanvasGroup")) { }
    public CanvasGroup(Instance? parent) : base(Create("CanvasGroup")) => Parent = parent!;
    public object? GroupTransparency
    {
        get => Get<object?>("GroupTransparency")!;
        set => Set("GroupTransparency", value);
    }
}

public partial class CausticsEffect : LightingEffect
{
    protected internal CausticsEffect(Handle handle) : base(handle) { }
    public CausticsEffect() : base(Create("CausticsEffect")) { }
    public CausticsEffect(Instance? parent) : base(Create("CausticsEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class ChangeHistoryService : Service
{
    protected internal ChangeHistoryService(Handle handle) : base(handle) { }
    public Signal OnRecordingFinished
    {
        get => Get<Signal>("OnRecordingFinished")!;
    }
    public Signal OnRecordingStarted
    {
        get => Get<Signal>("OnRecordingStarted")!;
    }
    public Signal OnRedo
    {
        get => Get<Signal>("OnRedo")!;
    }
    public Signal OnUndo
    {
        get => Get<Signal>("OnUndo")!;
    }
    public void FinishRecording(string recordingId, object? operation = null) => Call("FinishRecording", [recordingId, operation]);
    public (bool, string?) GetCanRedo() => Call<(bool, string?)>("GetCanRedo", [])!;
    public (bool, string?) GetCanUndo() => Call<(bool, string?)>("GetCanUndo", [])!;
    public bool IsRecordingInProgress(string? recordingId = null) => Call<bool>("IsRecordingInProgress", [recordingId])!;
    public void Redo() => Call("Redo", []);
    public void ResetWaypoints() => Call("ResetWaypoints", []);
    public void SetEnabled(bool enabled) => Call("SetEnabled", [enabled]);
    public void SetWaypoint(string name) => Call("SetWaypoint", [name]);
    public string? TryBeginRecording(string name, string? displayName = null) => Call<string?>("TryBeginRecording", [name, displayName])!;
    public void Undo() => Call("Undo", []);
}

public partial class ChannelTabsConfiguration : Instance
{
    protected internal ChannelTabsConfiguration(Handle handle) : base(handle) { }
    public object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class CharacterAnimator : Instance
{
    protected internal CharacterAnimator(Handle handle) : base(handle) { }
    public CharacterAnimator() : base(Create("CharacterAnimator")) { }
    public CharacterAnimator(Instance? parent) : base(Create("CharacterAnimator")) => Parent = parent!;
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double FadeTime
    {
        get => Get<double>("FadeTime")!;
        set => Set("FadeTime", value);
    }
    public object? FallClip
    {
        get => Get<object?>("FallClip")!;
        set => Set("FallClip", value);
    }
    public string HorizontalSpeed
    {
        get => Get<string>("HorizontalSpeed")!;
        set => Set("HorizontalSpeed", value);
    }
    public object? IdleClip
    {
        get => Get<object?>("IdleClip")!;
        set => Set("IdleClip", value);
    }
    public object? JumpClip
    {
        get => Get<object?>("JumpClip")!;
        set => Set("JumpClip", value);
    }
    public object? LandClip
    {
        get => Get<object?>("LandClip")!;
        set => Set("LandClip", value);
    }
    public string RigMeshName
    {
        get => Get<string>("RigMeshName")!;
        set => Set("RigMeshName", value);
    }
    public double RunAnimationSpeed
    {
        get => Get<double>("RunAnimationSpeed")!;
        set => Set("RunAnimationSpeed", value);
    }
    public object? RunClip
    {
        get => Get<object?>("RunClip")!;
        set => Set("RunClip", value);
    }
    public double SprintAnimationSpeed
    {
        get => Get<double>("SprintAnimationSpeed")!;
        set => Set("SprintAnimationSpeed", value);
    }
    public object? SprintClip
    {
        get => Get<object?>("SprintClip")!;
        set => Set("SprintClip", value);
    }
    public string State
    {
        get => Get<string>("State")!;
        set => Set("State", value);
    }
    public string Status
    {
        get => Get<string>("Status")!;
        set => Set("Status", value);
    }
    public double WalkAnimationSpeed
    {
        get => Get<double>("WalkAnimationSpeed")!;
        set => Set("WalkAnimationSpeed", value);
    }
    public object? WalkClip
    {
        get => Get<object?>("WalkClip")!;
        set => Set("WalkClip", value);
    }
}

public partial class CharacterController : Instance
{
    protected internal CharacterController(Handle handle) : base(handle) { }
    public CharacterController() : base(Create("CharacterController")) { }
    public CharacterController(Instance? parent) : base(Create("CharacterController")) => Parent = parent!;
    public bool AutoRotate
    {
        get => Get<bool>("AutoRotate")!;
        set => Set("AutoRotate", value);
    }
    public double CoyoteTime
    {
        get => Get<double>("CoyoteTime")!;
        set => Set("CoyoteTime", value);
    }
    public double Gravity
    {
        get => Get<double>("Gravity")!;
        set => Set("Gravity", value);
    }
    public bool JumpEnabled
    {
        get => Get<bool>("JumpEnabled")!;
        set => Set("JumpEnabled", value);
    }
    public double JumpHeight
    {
        get => Get<double>("JumpHeight")!;
        set => Set("JumpHeight", value);
    }
    public double KnockbackDamping
    {
        get => Get<double>("KnockbackDamping")!;
        set => Set("KnockbackDamping", value);
    }
    public double KnockbackMass
    {
        get => Get<double>("KnockbackMass")!;
        set => Set("KnockbackMass", value);
    }
    public double MaxFallSpeed
    {
        get => Get<double>("MaxFallSpeed")!;
        set => Set("MaxFallSpeed", value);
    }
    public double MaxSlopeAngle
    {
        get => Get<double>("MaxSlopeAngle")!;
        set => Set("MaxSlopeAngle", value);
    }
    public double VerticalSpeed
    {
        get => Get<double>("VerticalSpeed")!;
        set => Set("VerticalSpeed", value);
    }
    public double WalkSpeed
    {
        get => Get<double>("WalkSpeed")!;
        set => Set("WalkSpeed", value);
    }
    public object? ApplyImpulse(Vector3 impulse) => Call<object?>("ApplyImpulse", [impulse])!;
    public object? Jump() => Call<object?>("Jump", [])!;
    public object? Move(Vector3 input_direction) => Call<object?>("Move", [input_direction])!;
}

public partial class Part2D : WorldObject2D
{
    protected internal Part2D(Handle handle) : base(handle) { }
    public Part2D() : base(Create("Part2D")) { }
    public Part2D(Instance? parent) : base(Create("Part2D")) => Parent = parent!;
    public bool Anchored
    {
        get => Get<bool>("Anchored")!;
        set => Set("Anchored", value);
    }
    public double AngularVelocity
    {
        get => Get<double>("AngularVelocity")!;
        set => Set("AngularVelocity", value);
    }
    public double AssemblyAngularVelocity
    {
        get => Get<double>("AssemblyAngularVelocity")!;
        set => Set("AssemblyAngularVelocity", value);
    }
    public Vector2 AssemblyLinearVelocity
    {
        get => Get<Vector2>("AssemblyLinearVelocity")!;
        set => Set("AssemblyLinearVelocity", value);
    }
    public double AssemblyMass
    {
        get => Get<double>("AssemblyMass")!;
        set => Set("AssemblyMass", value);
    }
    public bool CanCollide
    {
        get => Get<bool>("CanCollide")!;
        set => Set("CanCollide", value);
    }
    public bool CanQuery
    {
        get => Get<bool>("CanQuery")!;
        set => Set("CanQuery", value);
    }
    public bool CanTouch
    {
        get => Get<bool>("CanTouch")!;
        set => Set("CanTouch", value);
    }
    public string CollisionGroup
    {
        get => Get<string>("CollisionGroup")!;
        set => Set("CollisionGroup", value);
    }
    public object? CustomPhysicalProperties
    {
        get => Get<object?>("CustomPhysicalProperties")!;
        set => Set("CustomPhysicalProperties", value);
    }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double Elasticity
    {
        get => Get<double>("Elasticity")!;
        set => Set("Elasticity", value);
    }
    public double Friction
    {
        get => Get<double>("Friction")!;
        set => Set("Friction", value);
    }
    public bool IsBall
    {
        get => Get<bool>("IsBall")!;
        set => Set("IsBall", value);
    }
    public double Mass
    {
        get => Get<double>("Mass")!;
        set => Set("Mass", value);
    }
    public object? Shape
    {
        get => Get<object?>("Shape")!;
        set => Set("Shape", value);
    }
    public Vector2 Velocity
    {
        get => Get<Vector2>("Velocity")!;
        set => Set("Velocity", value);
    }
    public double VelocityX
    {
        get => Get<double>("VelocityX")!;
        set => Set("VelocityX", value);
    }
    public double VelocityY
    {
        get => Get<double>("VelocityY")!;
        set => Set("VelocityY", value);
    }
    public Signal TouchEnded
    {
        get => Get<Signal>("TouchEnded")!;
    }
    public Signal Touched
    {
        get => Get<Signal>("Touched")!;
    }
    /// <summary>Adds angular impulse.</summary>
    public void ApplyAngularImpulse(double impulse) => Call("ApplyAngularImpulse", [impulse]);
    /// <summary>Adds a physics impulse, evaluated on the next simulation step.</summary>
    public void ApplyImpulse(Vector2 impulse) => Call("ApplyImpulse", [impulse]);
    public object? ApplyImpulseAtPosition(Vector2 impulse, Vector2 position) => Call<object?>("ApplyImpulseAtPosition", [impulse, position])!;
    public object? GetMass() => Call<object?>("GetMass", [])!;
    public object? GetTouchingParts() => Call<object?>("GetTouchingParts", [])!;
}

public partial class CharacterController2D : Part2D
{
    protected internal CharacterController2D(Handle handle) : base(handle) { }
    public CharacterController2D() : base(Create("CharacterController2D")) { }
    public CharacterController2D(Instance? parent) : base(Create("CharacterController2D")) => Parent = parent!;
    public bool Grounded
    {
        get => Get<bool>("Grounded")!;
        set => Set("Grounded", value);
    }
    public new object? ApplyAngularImpulse() => Call<object?>("ApplyAngularImpulse", [])!;
    public new object? ApplyImpulse() => Call<object?>("ApplyImpulse", [])!;
    public object? Move(double? dt = null) => Call<object?>("Move", [dt])!;
}

public partial class CharacterInput : Instance
{
    protected internal CharacterInput(Handle handle) : base(handle) { }
    public CharacterInput() : base(Create("CharacterInput")) { }
    public CharacterInput(Instance? parent) : base(Create("CharacterInput")) => Parent = parent!;
}

public partial class CharacterModel : Model
{
    protected internal CharacterModel(Handle handle) : base(handle) { }
    public CharacterModel() : base(Create("CharacterModel")) { }
    public CharacterModel(Instance? parent) : base(Create("CharacterModel")) => Parent = parent!;
    public double OwnerUserId
    {
        get => Get<double>("OwnerUserId")!;
        set => Set("OwnerUserId", value);
    }
    public new object? PrimaryPart
    {
        get => Get<object?>("PrimaryPart")!;
        set => Set("PrimaryPart", value);
    }
    public object? RootPart
    {
        get => Get<object?>("RootPart")!;
        set => Set("RootPart", value);
    }
    public new object? GetPivot() => Call<object?>("GetPivot", [])!;
    public new object? PivotTo(CFrame arg1) => Call<object?>("PivotTo", [arg1])!;
}

public partial class CharacterMotor : Instance
{
    protected internal CharacterMotor(Handle handle) : base(handle) { }
    public CharacterMotor() : base(Create("CharacterMotor")) { }
    public CharacterMotor(Instance? parent) : base(Create("CharacterMotor")) => Parent = parent!;
    public double MaxFrameTime
    {
        get => Get<double>("MaxFrameTime")!;
        set => Set("MaxFrameTime", value);
    }
    public double StepsPerSecond
    {
        get => Get<double>("StepsPerSecond")!;
        set => Set("StepsPerSecond", value);
    }
}

public partial class CharacterPhysicsSolver : Instance
{
    protected internal CharacterPhysicsSolver(Handle handle) : base(handle) { }
    public CharacterPhysicsSolver() : base(Create("CharacterPhysicsSolver")) { }
    public CharacterPhysicsSolver(Instance? parent) : base(Create("CharacterPhysicsSolver")) => Parent = parent!;
    public bool ArmSwingEnabled
    {
        get => Get<bool>("ArmSwingEnabled")!;
        set => Set("ArmSwingEnabled", value);
    }
    public bool BalanceEnabled
    {
        get => Get<bool>("BalanceEnabled")!;
        set => Set("BalanceEnabled", value);
    }
    public double BalanceStrength
    {
        get => Get<double>("BalanceStrength")!;
        set => Set("BalanceStrength", value);
    }
    public Vector3 CenterOfMass
    {
        get => Get<Vector3>("CenterOfMass")!;
        set => Set("CenterOfMass", value);
    }
    public double ContactReach
    {
        get => Get<double>("ContactReach")!;
        set => Set("ContactReach", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FootIKEnabled
    {
        get => Get<bool>("FootIKEnabled")!;
        set => Set("FootIKEnabled", value);
    }
    public double FootLift
    {
        get => Get<double>("FootLift")!;
        set => Set("FootLift", value);
    }
    public Vector3 GroundNormal
    {
        get => Get<Vector3>("GroundNormal")!;
        set => Set("GroundNormal", value);
    }
    public double HandContactCount
    {
        get => Get<double>("HandContactCount")!;
        set => Set("HandContactCount", value);
    }
    public bool HandIKEnabled
    {
        get => Get<bool>("HandIKEnabled")!;
        set => Set("HandIKEnabled", value);
    }
    public bool HasSupport
    {
        get => Get<bool>("HasSupport")!;
        set => Set("HasSupport", value);
    }
    public bool HeadStabilizationEnabled
    {
        get => Get<bool>("HeadStabilizationEnabled")!;
        set => Set("HeadStabilizationEnabled", value);
    }
    public double HorizontalSpeed
    {
        get => Get<double>("HorizontalSpeed")!;
        set => Set("HorizontalSpeed", value);
    }
    public double ImpactCompression
    {
        get => Get<double>("ImpactCompression")!;
        set => Set("ImpactCompression", value);
    }
    public bool IsGrounded
    {
        get => Get<bool>("IsGrounded")!;
        set => Set("IsGrounded", value);
    }
    public bool IsReady
    {
        get => Get<bool>("IsReady")!;
        set => Set("IsReady", value);
    }
    public Vector3 LeftFootTarget
    {
        get => Get<Vector3>("LeftFootTarget")!;
        set => Set("LeftFootTarget", value);
    }
    public Vector3 LeftHandTarget
    {
        get => Get<Vector3>("LeftHandTarget")!;
        set => Set("LeftHandTarget", value);
    }
    public double PoseBlend
    {
        get => Get<double>("PoseBlend")!;
        set => Set("PoseBlend", value);
    }
    public double ReactionStrength
    {
        get => Get<double>("ReactionStrength")!;
        set => Set("ReactionStrength", value);
    }
    public object? RigMesh
    {
        get => Get<object?>("RigMesh")!;
        set => Set("RigMesh", value);
    }
    public string RigMeshName
    {
        get => Get<string>("RigMeshName")!;
        set => Set("RigMeshName", value);
    }
    public Vector3 RightFootTarget
    {
        get => Get<Vector3>("RightFootTarget")!;
        set => Set("RightFootTarget", value);
    }
    public Vector3 RightHandTarget
    {
        get => Get<Vector3>("RightHandTarget")!;
        set => Set("RightHandTarget", value);
    }
    public double SolveCount
    {
        get => Get<double>("SolveCount")!;
        set => Set("SolveCount", value);
    }
    public string Status
    {
        get => Get<string>("Status")!;
        set => Set("Status", value);
    }
    public double StepDuration
    {
        get => Get<double>("StepDuration")!;
        set => Set("StepDuration", value);
    }
    public double StrideLength
    {
        get => Get<double>("StrideLength")!;
        set => Set("StrideLength", value);
    }
    public Vector3 SupportCenter
    {
        get => Get<Vector3>("SupportCenter")!;
        set => Set("SupportCenter", value);
    }
}

public partial class CharacterService : Service
{
    protected internal CharacterService(Handle handle) : base(handle) { }
    public bool CharacterAutoLoads
    {
        get => Get<bool>("CharacterAutoLoads")!;
        set => Set("CharacterAutoLoads", value);
    }
    public bool NativeInputEnabled
    {
        get => Get<bool>("NativeInputEnabled")!;
        set => Set("NativeInputEnabled", value);
    }
    public double RespawnTime
    {
        get => Get<double>("RespawnTime")!;
        set => Set("RespawnTime", value);
    }
    public object? GetCharacter() => Call<object?>("GetCharacter", [])!;
    public object? Jump() => Call<object?>("Jump", [])!;
    public object? LoadCharacter() => Call<object?>("LoadCharacter", [])!;
    public object? LoadPlayer() => Call<object?>("LoadPlayer", [])!;
    public object? SetMoveDirection(Vector3 move_direction) => Call<object?>("SetMoveDirection", [move_direction])!;
    public object? UnloadCharacter() => Call<object?>("UnloadCharacter", [])!;
    public object? UnloadPlayer() => Call<object?>("UnloadPlayer", [])!;
}

public partial class ChatInputBarConfiguration : Instance
{
    protected internal ChatInputBarConfiguration(Handle handle) : base(handle) { }
    public object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class ChatWindowConfiguration : Instance
{
    protected internal ChatWindowConfiguration(Handle handle) : base(handle) { }
    public object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class SoundEffect : Instance
{
    protected internal SoundEffect(Handle handle) : base(handle) { }
}

public partial class ChorusSoundEffect : SoundEffect
{
    protected internal ChorusSoundEffect(Handle handle) : base(handle) { }
    public ChorusSoundEffect() : base(Create("ChorusSoundEffect")) { }
    public ChorusSoundEffect(Instance? parent) : base(Create("ChorusSoundEffect")) => Parent = parent!;
}

public partial class ChromaticAberrationEffect : LightingEffect
{
    protected internal ChromaticAberrationEffect(Handle handle) : base(handle) { }
    public ChromaticAberrationEffect() : base(Create("ChromaticAberrationEffect")) { }
    public ChromaticAberrationEffect(Instance? parent) : base(Create("ChromaticAberrationEffect")) => Parent = parent!;
}

public partial class ClickDetector : Instance
{
    protected internal ClickDetector(Handle handle) : base(handle) { }
    public ClickDetector() : base(Create("ClickDetector")) { }
    public ClickDetector(Instance? parent) : base(Create("ClickDetector")) => Parent = parent!;
    public string CursorIcon
    {
        get => Get<string>("CursorIcon")!;
        set => Set("CursorIcon", value);
    }
    public object? CursorIconContent
    {
        get => Get<object?>("CursorIconContent")!;
        set => Set("CursorIconContent", value);
    }
    public double MaxActivationDistance
    {
        get => Get<double>("MaxActivationDistance")!;
        set => Set("MaxActivationDistance", value);
    }
    public Signal MouseClick
    {
        get => Get<Signal>("MouseClick")!;
    }
    public Signal MouseHoverEnter
    {
        get => Get<Signal>("MouseHoverEnter")!;
    }
    public Signal MouseHoverLeave
    {
        get => Get<Signal>("MouseHoverLeave")!;
    }
    public Signal RightMouseClick
    {
        get => Get<Signal>("RightMouseClick")!;
    }
}

public partial class Cloth : Instance
{
    protected internal Cloth(Handle handle) : base(handle) { }
    public Cloth() : base(Create("Cloth")) { }
    public Cloth(Instance? parent) : base(Create("Cloth")) => Parent = parent!;
    public object? Attachment0
    {
        get => Get<object?>("Attachment0")!;
        set => Set("Attachment0", value);
    }
    public object? Attachment1
    {
        get => Get<object?>("Attachment1")!;
        set => Set("Attachment1", value);
    }
    public double BendStiffness
    {
        get => Get<double>("BendStiffness")!;
        set => Set("BendStiffness", value);
    }
    public bool CanCollide
    {
        get => Get<bool>("CanCollide")!;
        set => Set("CanCollide", value);
    }
    public object? ClothType
    {
        get => Get<object?>("ClothType")!;
        set => Set("ClothType", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public bool CustomPins
    {
        get => Get<bool>("CustomPins")!;
        set => Set("CustomPins", value);
    }
    public double Damping
    {
        get => Get<double>("Damping")!;
        set => Set("Damping", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double FoldCount
    {
        get => Get<double>("FoldCount")!;
        set => Set("FoldCount", value);
    }
    public double FoldDepth
    {
        get => Get<double>("FoldDepth")!;
        set => Set("FoldDepth", value);
    }
    public double FoldStiffness
    {
        get => Get<double>("FoldStiffness")!;
        set => Set("FoldStiffness", value);
    }
    public Vector3 Force
    {
        get => Get<Vector3>("Force")!;
        set => Set("Force", value);
    }
    public double GatherRatio
    {
        get => Get<double>("GatherRatio")!;
        set => Set("GatherRatio", value);
    }
    public double Mass
    {
        get => Get<double>("Mass")!;
        set => Set("Mass", value);
    }
    public string MaterialVariant
    {
        get => Get<string>("MaterialVariant")!;
        set => Set("MaterialVariant", value);
    }
    public double RenderSegmentsX
    {
        get => Get<double>("RenderSegmentsX")!;
        set => Set("RenderSegmentsX", value);
    }
    public double RenderSegmentsY
    {
        get => Get<double>("RenderSegmentsY")!;
        set => Set("RenderSegmentsY", value);
    }
    public double SegmentsX
    {
        get => Get<double>("SegmentsX")!;
        set => Set("SegmentsX", value);
    }
    public double SegmentsY
    {
        get => Get<double>("SegmentsY")!;
        set => Set("SegmentsY", value);
    }
    public bool SelfCollision
    {
        get => Get<bool>("SelfCollision")!;
        set => Set("SelfCollision", value);
    }
    public double ShearStiffness
    {
        get => Get<double>("ShearStiffness")!;
        set => Set("ShearStiffness", value);
    }
    public Vector2 Size
    {
        get => Get<Vector2>("Size")!;
        set => Set("Size", value);
    }
    public double SolverIterations
    {
        get => Get<double>("SolverIterations")!;
        set => Set("SolverIterations", value);
    }
    public double StretchStiffness
    {
        get => Get<double>("StretchStiffness")!;
        set => Set("StretchStiffness", value);
    }
    public Signal Touched
    {
        get => Get<Signal>("Touched")!;
    }
    public object? ApplyImpulse(params object?[] arguments) => Call<object?>("ApplyImpulse", arguments)!;
    public object? ClearPins(params object?[] arguments) => Call<object?>("ClearPins", arguments)!;
    public object? GetPinWeight(params object?[] arguments) => Call<object?>("GetPinWeight", arguments)!;
    public object? GetPins(params object?[] arguments) => Call<object?>("GetPins", arguments)!;
    public object? GetVertexCount(params object?[] arguments) => Call<object?>("GetVertexCount", arguments)!;
    public object? GetVertexPosition(params object?[] arguments) => Call<object?>("GetVertexPosition", arguments)!;
    public object? PinPoint(params object?[] arguments) => Call<object?>("PinPoint", arguments)!;
    public object? PinRegion(params object?[] arguments) => Call<object?>("PinRegion", arguments)!;
    public object? PinVertex(params object?[] arguments) => Call<object?>("PinVertex", arguments)!;
    public object? ResetSimulation(params object?[] arguments) => Call<object?>("ResetSimulation", arguments)!;
    public object? SetPinWeight(params object?[] arguments) => Call<object?>("SetPinWeight", arguments)!;
    public object? UnpinPoint(params object?[] arguments) => Call<object?>("UnpinPoint", arguments)!;
    public object? UnpinVertex(params object?[] arguments) => Call<object?>("UnpinVertex", arguments)!;
}

public partial class Clouds : Instance
{
    protected internal Clouds(Handle handle) : base(handle) { }
    public Clouds() : base(Create("Clouds")) { }
    public Clouds(Instance? parent) : base(Create("Clouds")) => Parent = parent!;
    public object? AntiAliasingEffect
    {
        get => Get<object?>("AntiAliasingEffect")!;
        set => Set("AntiAliasingEffect", value);
    }
    public object? Atmosphere
    {
        get => Get<object?>("Atmosphere")!;
        set => Set("Atmosphere", value);
    }
    public double Bias
    {
        get => Get<double>("Bias")!;
        set => Set("Bias", value);
    }
    public bool BloomEffect
    {
        get => Get<bool>("BloomEffect")!;
        set => Set("BloomEffect", value);
    }
    public double BlurEffect
    {
        get => Get<double>("BlurEffect")!;
        set => Set("BlurEffect", value);
    }
    public bool CastShadows
    {
        get => Get<bool>("CastShadows")!;
        set => Set("CastShadows", value);
    }
    public object? Clouds_
    {
        get => Get<object?>("Clouds")!;
        set => Set("Clouds", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public Color3 ColorCorrectionEffect
    {
        get => Get<Color3>("ColorCorrectionEffect")!;
        set => Set("ColorCorrectionEffect", value);
    }
    public double Cover
    {
        get => Get<double>("Cover")!;
        set => Set("Cover", value);
    }
    public Color3 Decay
    {
        get => Get<Color3>("Decay")!;
        set => Set("Decay", value);
    }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double DepthOfFieldEffect
    {
        get => Get<double>("DepthOfFieldEffect")!;
        set => Set("DepthOfFieldEffect", value);
    }
    public object? DitheringEffect
    {
        get => Get<object?>("DitheringEffect")!;
        set => Set("DitheringEffect", value);
    }
    public double DustAmount
    {
        get => Get<double>("DustAmount")!;
        set => Set("DustAmount", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FXAA
    {
        get => Get<bool>("FXAA")!;
        set => Set("FXAA", value);
    }
    public double Feather
    {
        get => Get<double>("Feather")!;
        set => Set("Feather", value);
    }
    public double Glare
    {
        get => Get<double>("Glare")!;
        set => Set("Glare", value);
    }
    public Color3 GroundColor
    {
        get => Get<Color3>("GroundColor")!;
        set => Set("GroundColor", value);
    }
    public double Haze
    {
        get => Get<double>("Haze")!;
        set => Set("Haze", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public Color3 HorizonColor
    {
        get => Get<Color3>("HorizonColor")!;
        set => Set("HorizonColor", value);
    }
    public double Intensity
    {
        get => Get<double>("Intensity")!;
        set => Set("Intensity", value);
    }
    public bool MSAA
    {
        get => Get<bool>("MSAA")!;
        set => Set("MSAA", value);
    }
    public double MaxDistance
    {
        get => Get<double>("MaxDistance")!;
        set => Set("MaxDistance", value);
    }
    public double Midpoint
    {
        get => Get<double>("Midpoint")!;
        set => Set("Midpoint", value);
    }
    public double Offset
    {
        get => Get<double>("Offset")!;
        set => Set("Offset", value);
    }
    public double Quality
    {
        get => Get<double>("Quality")!;
        set => Set("Quality", value);
    }
    public object? RenderQualityEffect
    {
        get => Get<object?>("RenderQualityEffect")!;
        set => Set("RenderQualityEffect", value);
    }
    public double ResolutionScale
    {
        get => Get<double>("ResolutionScale")!;
        set => Set("ResolutionScale", value);
    }
    public double Roundness
    {
        get => Get<double>("Roundness")!;
        set => Set("Roundness", value);
    }
    public double SSAOEffect
    {
        get => Get<double>("SSAOEffect")!;
        set => Set("SSAOEffect", value);
    }
    public double SampleCount
    {
        get => Get<double>("SampleCount")!;
        set => Set("SampleCount", value);
    }
    public object? ScreenSpaceReflectionsEffect
    {
        get => Get<object?>("ScreenSpaceReflectionsEffect")!;
        set => Set("ScreenSpaceReflectionsEffect", value);
    }
    public double ShadowIntensity
    {
        get => Get<double>("ShadowIntensity")!;
        set => Set("ShadowIntensity", value);
    }
    public double ShadowMaxDistance
    {
        get => Get<double>("ShadowMaxDistance")!;
        set => Set("ShadowMaxDistance", value);
    }
    public double ShadowScale
    {
        get => Get<double>("ShadowScale")!;
        set => Set("ShadowScale", value);
    }
    public double ShadowSoftness
    {
        get => Get<double>("ShadowSoftness")!;
        set => Set("ShadowSoftness", value);
    }
    public double ShadowSpeed
    {
        get => Get<double>("ShadowSpeed")!;
        set => Set("ShadowSpeed", value);
    }
    public Color3 SkyColor
    {
        get => Get<Color3>("SkyColor")!;
        set => Set("SkyColor", value);
    }
    public double Spread
    {
        get => Get<double>("Spread")!;
        set => Set("Spread", value);
    }
    public double Stride
    {
        get => Get<double>("Stride")!;
        set => Set("Stride", value);
    }
    public Vector3 SunDirection
    {
        get => Get<Vector3>("SunDirection")!;
        set => Set("SunDirection", value);
    }
    public double SunIntensity
    {
        get => Get<double>("SunIntensity")!;
        set => Set("SunIntensity", value);
    }
    public object? SunRaysEffect
    {
        get => Get<object?>("SunRaysEffect")!;
        set => Set("SunRaysEffect", value);
    }
    public bool TAA
    {
        get => Get<bool>("TAA")!;
        set => Set("TAA", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public object? VignetteEffect
    {
        get => Get<object?>("VignetteEffect")!;
        set => Set("VignetteEffect", value);
    }
}

public partial class CollaborationService : Service
{
    protected internal CollaborationService(Handle handle) : base(handle) { }
}

public partial class CollectionService : Service
{
    protected internal CollectionService(Handle handle) : base(handle) { }
    public new void AddTag(Instance instance, string tag) => Call("AddTag", [instance, tag]);
    public string[] GetAllTags() => Call<string[]>("GetAllTags", [])!;
    public Signal GetInstanceAddedSignal(string tag) => Call<Signal>("GetInstanceAddedSignal", [tag])!;
    public Signal GetInstanceRemovedSignal(string tag) => Call<Signal>("GetInstanceRemovedSignal", [tag])!;
    public Instance[] GetTagged(string tag) => Call<Instance[]>("GetTagged", [tag])!;
    public new string[] GetTags(Instance instance) => Call<string[]>("GetTags", [instance])!;
    public new bool HasTag(Instance instance, string tag) => Call<bool>("HasTag", [instance, tag])!;
    public new void RemoveTag(Instance instance, string tag) => Call("RemoveTag", [instance, tag]);
}

public partial class CollisionController : Instance
{
    protected internal CollisionController(Handle handle) : base(handle) { }
    public CollisionController() : base(Create("CollisionController")) { }
    public CollisionController(Instance? parent) : base(Create("CollisionController")) => Parent = parent!;
    public double HalfHeight
    {
        get => Get<double>("HalfHeight")!;
        set => Set("HalfHeight", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double SkinWidth
    {
        get => Get<double>("SkinWidth")!;
        set => Set("SkinWidth", value);
    }
    public double StepHeight
    {
        get => Get<double>("StepHeight")!;
        set => Set("StepHeight", value);
    }
    public double SweepIterations
    {
        get => Get<double>("SweepIterations")!;
        set => Set("SweepIterations", value);
    }
}

public partial class Color3Value : ValueBase
{
    protected internal Color3Value(Handle handle) : base(handle) { }
    public Color3Value() : base(Create("Color3Value")) { }
    public Color3Value(Instance? parent) : base(Create("Color3Value")) => Parent = parent!;
    public Color3 Value
    {
        get => Get<Color3>("Value")!;
        set => Set("Value", value);
    }
}

public partial class ColorCorrectionEffect : LightingEffect
{
    protected internal ColorCorrectionEffect(Handle handle) : base(handle) { }
    public ColorCorrectionEffect() : base(Create("ColorCorrectionEffect")) { }
    public ColorCorrectionEffect(Instance? parent) : base(Create("ColorCorrectionEffect")) => Parent = parent!;
    public object? Brightness
    {
        get => Get<object?>("Brightness")!;
        set => Set("Brightness", value);
    }
    public object? Contrast
    {
        get => Get<object?>("Contrast")!;
        set => Set("Contrast", value);
    }
    public object? Saturation
    {
        get => Get<object?>("Saturation")!;
        set => Set("Saturation", value);
    }
    public object? TintColor
    {
        get => Get<object?>("TintColor")!;
        set => Set("TintColor", value);
    }
}

public partial class ColorGradingEffect : LightingEffect
{
    protected internal ColorGradingEffect(Handle handle) : base(handle) { }
    public ColorGradingEffect() : base(Create("ColorGradingEffect")) { }
    public ColorGradingEffect(Instance? parent) : base(Create("ColorGradingEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class ColorLUTEffect : LightingEffect
{
    protected internal ColorLUTEffect(Handle handle) : base(handle) { }
    public ColorLUTEffect() : base(Create("ColorLUTEffect")) { }
    public ColorLUTEffect(Instance? parent) : base(Create("ColorLUTEffect")) => Parent = parent!;
    public string LUT
    {
        get => Get<string>("LUT")!;
        set => Set("LUT", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
}

public partial class ColorSequenceValue : ValueBase
{
    protected internal ColorSequenceValue(Handle handle) : base(handle) { }
    public ColorSequenceValue() : base(Create("ColorSequenceValue")) { }
    public ColorSequenceValue(Instance? parent) : base(Create("ColorSequenceValue")) => Parent = parent!;
    public ColorSequence Value
    {
        get => Get<ColorSequence>("Value")!;
        set => Set("Value", value);
    }
}

public partial class CompressorSoundEffect : SoundEffect
{
    protected internal CompressorSoundEffect(Handle handle) : base(handle) { }
    public CompressorSoundEffect() : base(Create("CompressorSoundEffect")) { }
    public CompressorSoundEffect(Instance? parent) : base(Create("CompressorSoundEffect")) => Parent = parent!;
}

public partial class ConeHandleAdornment : ValueBase
{
    protected internal ConeHandleAdornment(Handle handle) : base(handle) { }
    public ConeHandleAdornment() : base(Create("ConeHandleAdornment")) { }
    public ConeHandleAdornment(Instance? parent) : base(Create("ConeHandleAdornment")) => Parent = parent!;
    public object? AdornCullingMode
    {
        get => Get<object?>("AdornCullingMode")!;
        set => Set("AdornCullingMode", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public bool AlwaysOnTop
    {
        get => Get<bool>("AlwaysOnTop")!;
        set => Set("AlwaysOnTop", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public object? Shading
    {
        get => Get<object?>("Shading")!;
        set => Set("Shading", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
}

public partial class Configuration : Instance
{
    protected internal Configuration(Handle handle) : base(handle) { }
    public Configuration() : base(Create("Configuration")) { }
    public Configuration(Instance? parent) : base(Create("Configuration")) => Parent = parent!;
}

public partial class ConsoleService : Service
{
    protected internal ConsoleService(Handle handle) : base(handle) { }
    public double CommandRevision
    {
        get => Get<double>("CommandRevision")!;
        set => Set("CommandRevision", value);
    }
    public bool CommandsEnabled
    {
        get => Get<bool>("CommandsEnabled")!;
        set => Set("CommandsEnabled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool HasCommands
    {
        get => Get<bool>("HasCommands")!;
        set => Set("HasCommands", value);
    }
    public object? GetCommands() => Call<object?>("GetCommands", [])!;
    public object? RegisterCommand(string name, object? arg2 = null, string? description = null) => Call<object?>("RegisterCommand", [name, arg2, description])!;
    public object? RunCommand(string arg1) => Call<object?>("RunCommand", [arg1])!;
    public object? SetEnabled(bool enabled) => Call<object?>("SetEnabled", [enabled])!;
    public object? SetRemoteCommandCount(double count_value, double revision_value) => Call<object?>("SetRemoteCommandCount", [count_value, revision_value])!;
    public object? UnregisterCommand(string name) => Call<object?>("UnregisterCommand", [name])!;
}

public partial class ContentProvider : Service
{
    protected internal ContentProvider(Handle handle) : base(handle) { }
    public object? DownloadZip(string url, string location, bool? strip_root = null) => Call<object?>("DownloadZip", [url, location, strip_root])!;
    public Task<object?> PreloadAsync() => CallAsync<object?>("PreloadAsync", []);
}

public partial class ContextActionService : Service
{
    protected internal ContextActionService(Handle handle) : base(handle) { }
    public object? BindAction(string name, object? arg2, bool arg3, double priority) => Call<object?>("BindAction", [name, arg2, arg3, priority])!;
    public object? BindActionAtPriority(string name, object? arg2, bool arg3, double priority) => Call<object?>("BindActionAtPriority", [name, arg2, arg3, priority])!;
    public object? ExportActionMap() => Call<object?>("ExportActionMap", [])!;
    public object? GetActionBindings() => Call<object?>("GetActionBindings", [])!;
    public object? GetAllBoundActionInfo() => Call<object?>("GetAllBoundActionInfo", [])!;
    public object? GetBoundActionInfo(string name) => Call<object?>("GetBoundActionInfo", [name])!;
    public object? ImportActionMap() => Call<object?>("ImportActionMap", [])!;
    public object? KeyCode() => Call<object?>("KeyCode", [])!;
    public object? PlayerActions() => Call<object?>("PlayerActions", [])!;
    public object? ResetActionBindings() => Call<object?>("ResetActionBindings", [])!;
    public object? SetActionBindings() => Call<object?>("SetActionBindings", [])!;
    public object? UnbindAction(string arg1) => Call<object?>("UnbindAction", [arg1])!;
    public object? UnbindAllActions() => Call<object?>("UnbindAllActions", [])!;
    public object? UserInputType() => Call<object?>("UserInputType", [])!;
}

public partial class CylinderHandleAdornment : ValueBase
{
    protected internal CylinderHandleAdornment(Handle handle) : base(handle) { }
    public CylinderHandleAdornment() : base(Create("CylinderHandleAdornment")) { }
    public CylinderHandleAdornment(Instance? parent) : base(Create("CylinderHandleAdornment")) => Parent = parent!;
    public object? AdornCullingMode
    {
        get => Get<object?>("AdornCullingMode")!;
        set => Set("AdornCullingMode", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public bool AlwaysOnTop
    {
        get => Get<bool>("AlwaysOnTop")!;
        set => Set("AlwaysOnTop", value);
    }
    public double Angle
    {
        get => Get<double>("Angle")!;
        set => Set("Angle", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public double InnerRadius
    {
        get => Get<double>("InnerRadius")!;
        set => Set("InnerRadius", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public object? Shading
    {
        get => Get<object?>("Shading")!;
        set => Set("Shading", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
}

public partial class CylindricalConstraint : Constraint
{
    protected internal CylindricalConstraint(Handle handle) : base(handle) { }
    public CylindricalConstraint() : base(Create("CylindricalConstraint")) { }
    public CylindricalConstraint(Instance? parent) : base(Create("CylindricalConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class DDGIEffect : LightingEffect
{
    protected internal DDGIEffect(Handle handle) : base(handle) { }
    public DDGIEffect() : base(Create("DDGIEffect")) { }
    public DDGIEffect(Instance? parent) : base(Create("DDGIEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class DataModel : Instance
{
    protected internal DataModel(Handle handle) : base(handle) { }
    public string CurrentScene
    {
        get => Get<string>("CurrentScene")!;
        set => Set("CurrentScene", value);
    }
    public double GameId
    {
        get => Get<double>("GameId")!;
        set => Set("GameId", value);
    }
    public string JobId
    {
        get => Get<string>("JobId")!;
        set => Set("JobId", value);
    }
    public double PlaceId
    {
        get => Get<double>("PlaceId")!;
        set => Set("PlaceId", value);
    }
    public double PlaceVersion
    {
        get => Get<double>("PlaceVersion")!;
        set => Set("PlaceVersion", value);
    }
    public string PrivateServerId
    {
        get => Get<string>("PrivateServerId")!;
        set => Set("PrivateServerId", value);
    }
    public double PrivateServerOwnerId
    {
        get => Get<double>("PrivateServerOwnerId")!;
        set => Set("PrivateServerOwnerId", value);
    }
    public Signal Loaded
    {
        get => Get<Signal>("Loaded")!;
    }
    public Aerodynamics Aerodynamics
    {
        get => Get<Aerodynamics>("Aerodynamics")!;
        set => Set("Aerodynamics", value);
    }
    public AsepriteService AsepriteService
    {
        get => Get<AsepriteService>("AsepriteService")!;
        set => Set("AsepriteService", value);
    }
    public AssetService AssetService
    {
        get => Get<AssetService>("AssetService")!;
        set => Set("AssetService", value);
    }
    public CharacterService CharacterService
    {
        get => Get<CharacterService>("CharacterService")!;
        set => Set("CharacterService", value);
    }
    public CollectionService CollectionService
    {
        get => Get<CollectionService>("CollectionService")!;
        set => Set("CollectionService", value);
    }
    public ConsoleService ConsoleService
    {
        get => Get<ConsoleService>("ConsoleService")!;
        set => Set("ConsoleService", value);
    }
    public ContextActionService ContextActionService
    {
        get => Get<ContextActionService>("ContextActionService")!;
        set => Set("ContextActionService", value);
    }
    public DataStoreService DataStoreService
    {
        get => Get<DataStoreService>("DataStoreService")!;
        set => Set("DataStoreService", value);
    }
    public Debris Debris
    {
        get => Get<Debris>("Debris")!;
        set => Set("Debris", value);
    }
    public EncodingService EncodingService
    {
        get => Get<EncodingService>("EncodingService")!;
        set => Set("EncodingService", value);
    }
    public ExampleService ExampleService
    {
        get => Get<ExampleService>("ExampleService")!;
        set => Set("ExampleService", value);
    }
    public GitService GitService
    {
        get => Get<GitService>("GitService")!;
        set => Set("GitService", value);
    }
    public GuiService GuiService
    {
        get => Get<GuiService>("GuiService")!;
        set => Set("GuiService", value);
    }
    public HttpService HttpService
    {
        get => Get<HttpService>("HttpService")!;
        set => Set("HttpService", value);
    }
    public IconService IconService
    {
        get => Get<IconService>("IconService")!;
        set => Set("IconService", value);
    }
    public InsertService InsertService
    {
        get => Get<InsertService>("InsertService")!;
        set => Set("InsertService", value);
    }
    public Lighting Lighting
    {
        get => Get<Lighting>("Lighting")!;
        set => Set("Lighting", value);
    }
    public LocalizationService LocalizationService
    {
        get => Get<LocalizationService>("LocalizationService")!;
        set => Set("LocalizationService", value);
    }
    public LogService LogService
    {
        get => Get<LogService>("LogService")!;
        set => Set("LogService", value);
    }
    public LuauService LuauService
    {
        get => Get<LuauService>("LuauService")!;
        set => Set("LuauService", value);
    }
    public MarketplaceService MarketplaceService
    {
        get => Get<MarketplaceService>("MarketplaceService")!;
        set => Set("MarketplaceService", value);
    }
    public MaterialService MaterialService
    {
        get => Get<MaterialService>("MaterialService")!;
        set => Set("MaterialService", value);
    }
    public MatrixService MatrixService
    {
        get => Get<MatrixService>("MatrixService")!;
        set => Set("MatrixService", value);
    }
    public MemoryStoreService MemoryStoreService
    {
        get => Get<MemoryStoreService>("MemoryStoreService")!;
        set => Set("MemoryStoreService", value);
    }
    public MessagingService MessagingService
    {
        get => Get<MessagingService>("MessagingService")!;
        set => Set("MessagingService", value);
    }
    public ModService ModService
    {
        get => Get<ModService>("ModService")!;
        set => Set("ModService", value);
    }
    public PathfindingService PathfindingService
    {
        get => Get<PathfindingService>("PathfindingService")!;
        set => Set("PathfindingService", value);
    }
    public PathfindingService2D PathfindingService2D
    {
        get => Get<PathfindingService2D>("PathfindingService2D")!;
        set => Set("PathfindingService2D", value);
    }
    public Physics Physics
    {
        get => Get<Physics>("Physics")!;
        set => Set("Physics", value);
    }
    public PhysicsService PhysicsService
    {
        get => Get<PhysicsService>("PhysicsService")!;
        set => Set("PhysicsService", value);
    }
    public Players Players
    {
        get => Get<Players>("Players")!;
        set => Set("Players", value);
    }
    public RenderSettings RenderSettings
    {
        get => Get<RenderSettings>("RenderSettings")!;
        set => Set("RenderSettings", value);
    }
    public ReplicatedFirst ReplicatedFirst
    {
        get => Get<ReplicatedFirst>("ReplicatedFirst")!;
        set => Set("ReplicatedFirst", value);
    }
    public ReplicatedStorage ReplicatedStorage
    {
        get => Get<ReplicatedStorage>("ReplicatedStorage")!;
        set => Set("ReplicatedStorage", value);
    }
    public ReplicatorService ReplicatorService
    {
        get => Get<ReplicatorService>("ReplicatorService")!;
        set => Set("ReplicatorService", value);
    }
    public RunService RunService
    {
        get => Get<RunService>("RunService")!;
        set => Set("RunService", value);
    }
    public SceneService SceneService
    {
        get => Get<SceneService>("SceneService")!;
        set => Set("SceneService", value);
    }
    public SerializationService SerializationService
    {
        get => Get<SerializationService>("SerializationService")!;
        set => Set("SerializationService", value);
    }
    public ServerScriptService ServerScriptService
    {
        get => Get<ServerScriptService>("ServerScriptService")!;
        set => Set("ServerScriptService", value);
    }
    public ServerStorage ServerStorage
    {
        get => Get<ServerStorage>("ServerStorage")!;
        set => Set("ServerStorage", value);
    }
    public SharedStorage SharedStorage
    {
        get => Get<SharedStorage>("SharedStorage")!;
        set => Set("SharedStorage", value);
    }
    public SharedTableRegistry SharedTableRegistry
    {
        get => Get<SharedTableRegistry>("SharedTableRegistry")!;
        set => Set("SharedTableRegistry", value);
    }
    public SoundService SoundService
    {
        get => Get<SoundService>("SoundService")!;
        set => Set("SoundService", value);
    }
    public SpaceService SpaceService
    {
        get => Get<SpaceService>("SpaceService")!;
        set => Set("SpaceService", value);
    }
    public StarterGui StarterGui
    {
        get => Get<StarterGui>("StarterGui")!;
        set => Set("StarterGui", value);
    }
    public StarterPack StarterPack
    {
        get => Get<StarterPack>("StarterPack")!;
        set => Set("StarterPack", value);
    }
    public StarterPlayer StarterPlayer
    {
        get => Get<StarterPlayer>("StarterPlayer")!;
        set => Set("StarterPlayer", value);
    }
    public Stats Stats
    {
        get => Get<Stats>("Stats")!;
        set => Set("Stats", value);
    }
    public Teams Teams
    {
        get => Get<Teams>("Teams")!;
        set => Set("Teams", value);
    }
    public TeleportService TeleportService
    {
        get => Get<TeleportService>("TeleportService")!;
        set => Set("TeleportService", value);
    }
    public Terrain Terrain
    {
        get => Get<Terrain>("Terrain")!;
        set => Set("Terrain", value);
    }
    public TextChatService TextChatService
    {
        get => Get<TextChatService>("TextChatService")!;
        set => Set("TextChatService", value);
    }
    public TextService TextService
    {
        get => Get<TextService>("TextService")!;
        set => Set("TextService", value);
    }
    public TweenService TweenService
    {
        get => Get<TweenService>("TweenService")!;
        set => Set("TweenService", value);
    }
    public UserInputService UserInputService
    {
        get => Get<UserInputService>("UserInputService")!;
        set => Set("UserInputService", value);
    }
    public VRService VRService
    {
        get => Get<VRService>("VRService")!;
        set => Set("VRService", value);
    }
    public WindowService WindowService
    {
        get => Get<WindowService>("WindowService")!;
        set => Set("WindowService", value);
    }
    public Workspace Workspace
    {
        get => Get<Workspace>("Workspace")!;
        set => Set("Workspace", value);
    }
    public Workspace2D Workspace2D
    {
        get => Get<Workspace2D>("Workspace2D")!;
        set => Set("Workspace2D", value);
    }
    public object? BindToClose() => Call<object?>("BindToClose", [])!;
    public object? FindService(string name) => Call<object?>("FindService", [name])!;
    public Instance GetService(string name) => Call<Instance>("GetService", [name])!;
    public object? IsLoaded() => Call<object?>("IsLoaded", [])!;
}

public partial class DataStoreService : Service
{
    protected internal DataStoreService(Handle handle) : base(handle) { }
    public string Backend
    {
        get => Get<string>("Backend")!;
        set => Set("Backend", value);
    }
    public bool LimitReached
    {
        get => Get<bool>("LimitReached")!;
        set => Set("LimitReached", value);
    }
    public DataStore CreateDataStore(string name, string? scope = null) => Call<DataStore>("CreateDataStore", [name, scope])!;
    public DataStore CreateGlobalDataStore() => Call<DataStore>("CreateGlobalDataStore", [])!;
    public DataStore CreateOrderedDataStore(string name, string? scope = null) => Call<DataStore>("CreateOrderedDataStore", [name, scope])!;
    public object? GetBackend() => Call<object?>("GetBackend", [])!;
    public DataStore GetDataStore(string name, string? scope = null) => Call<DataStore>("GetDataStore", [name, scope])!;
    public DataStore GetGlobalDataStore() => Call<DataStore>("GetGlobalDataStore", [])!;
    public DataStore GetOrderedDataStore(string name, string? scope = null) => Call<DataStore>("GetOrderedDataStore", [name, scope])!;
    public double GetRequestBudgetForRequestType(object? requestType = null) => Call<double>("GetRequestBudgetForRequestType", [requestType])!;
    public void RemoveDataStore(string name, string? scope = null) => Call("RemoveDataStore", [name, scope]);
    public object? SetBackend(string kind_name) => Call<object?>("SetBackend", [kind_name])!;
}

public partial class Debris : Service
{
    protected internal Debris(Handle handle) : base(handle) { }
    public object? AddItem(object? arg1 = null, double? lifetime = null) => Call<object?>("AddItem", [arg1, lifetime])!;
}

public partial class Decal : Instance
{
    protected internal Decal(Handle handle) : base(handle) { }
    public Decal() : base(Create("Decal")) { }
    public Decal(Instance? parent) : base(Create("Decal")) => Parent = parent!;
    public bool AutoLocalize
    {
        get => Get<bool>("AutoLocalize")!;
        set => Set("AutoLocalize", value);
    }
    public bool CastShadows
    {
        get => Get<bool>("CastShadows")!;
        set => Set("CastShadows", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Culling
    {
        get => Get<bool>("Culling")!;
        set => Set("Culling", value);
    }
    public double EmissiveStrength
    {
        get => Get<double>("EmissiveStrength")!;
        set => Set("EmissiveStrength", value);
    }
    public Color3 EmissiveTint
    {
        get => Get<Color3>("EmissiveTint")!;
        set => Set("EmissiveTint", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Face
    {
        get => Get<object?>("Face")!;
        set => Set("Face", value);
    }
    public string MetalnessMap
    {
        get => Get<string>("MetalnessMap")!;
        set => Set("MetalnessMap", value);
    }
    public string NormalMap
    {
        get => Get<string>("NormalMap")!;
        set => Set("NormalMap", value);
    }
    public double OffsetStudsU
    {
        get => Get<double>("OffsetStudsU")!;
        set => Set("OffsetStudsU", value);
    }
    public double OffsetStudsV
    {
        get => Get<double>("OffsetStudsV")!;
        set => Set("OffsetStudsV", value);
    }
    public bool ReceiveShadows
    {
        get => Get<bool>("ReceiveShadows")!;
        set => Set("ReceiveShadows", value);
    }
    public Enum.ResamplerMode ResampleMode
    {
        get => Get<Enum.ResamplerMode>("ResampleMode")!;
        set => Set("ResampleMode", value);
    }
    public double Rotation
    {
        get => Get<double>("Rotation")!;
        set => Set("Rotation", value);
    }
    public string RoughnessMap
    {
        get => Get<string>("RoughnessMap")!;
        set => Set("RoughnessMap", value);
    }
    public bool Stretch
    {
        get => Get<bool>("Stretch")!;
        set => Set("Stretch", value);
    }
    public double StudsPerTileU
    {
        get => Get<double>("StudsPerTileU")!;
        set => Set("StudsPerTileU", value);
    }
    public double StudsPerTileV
    {
        get => Get<double>("StudsPerTileV")!;
        set => Set("StudsPerTileV", value);
    }
    public string Texture
    {
        get => Get<string>("Texture")!;
        set => Set("Texture", value);
    }
    public string TexturePack
    {
        get => Get<string>("TexturePack")!;
        set => Set("TexturePack", value);
    }
    public string TexturePackMetadata
    {
        get => Get<string>("TexturePackMetadata")!;
        set => Set("TexturePackMetadata", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public Vector2 UVOffset
    {
        get => Get<Vector2>("UVOffset")!;
        set => Set("UVOffset", value);
    }
    public Vector2 UVScale
    {
        get => Get<Vector2>("UVScale")!;
        set => Set("UVScale", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
    public double ZOffset
    {
        get => Get<double>("ZOffset")!;
        set => Set("ZOffset", value);
    }
}

public partial class DepthOfFieldEffect : LightingEffect
{
    protected internal DepthOfFieldEffect(Handle handle) : base(handle) { }
    public DepthOfFieldEffect() : base(Create("DepthOfFieldEffect")) { }
    public DepthOfFieldEffect(Instance? parent) : base(Create("DepthOfFieldEffect")) => Parent = parent!;
    public object? FarIntensity
    {
        get => Get<object?>("FarIntensity")!;
        set => Set("FarIntensity", value);
    }
    public object? FocusDistance
    {
        get => Get<object?>("FocusDistance")!;
        set => Set("FocusDistance", value);
    }
    public object? InFocusRadius
    {
        get => Get<object?>("InFocusRadius")!;
        set => Set("InFocusRadius", value);
    }
    public object? NearIntensity
    {
        get => Get<object?>("NearIntensity")!;
        set => Set("NearIntensity", value);
    }
}

public partial class DialogService : Service
{
    protected internal DialogService(Handle handle) : base(handle) { }
    public object? PickFile(string? default_location = null) => Call<object?>("PickFile", [default_location])!;
    public object? PickFolder(string? default_location = null) => Call<object?>("PickFolder", [default_location])!;
}

public partial class DiscordRPC : Service
{
    protected internal DiscordRPC(Handle handle) : base(handle) { }
    public object? ClearPresence() => Call<object?>("ClearPresence", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? SetPresence() => Call<object?>("SetPresence", [])!;
}

public partial class Distortion : Instance
{
    protected internal Distortion(Handle handle) : base(handle) { }
    public Distortion() : base(Create("Distortion")) { }
    public Distortion(Instance? parent) : base(Create("Distortion")) => Parent = parent!;
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public double EdgeFade
    {
        get => Get<double>("EdgeFade")!;
        set => Set("EdgeFade", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Scale
    {
        get => Get<double>("Scale")!;
        set => Set("Scale", value);
    }
    public double Speed
    {
        get => Get<double>("Speed")!;
        set => Set("Speed", value);
    }
    public double Strength
    {
        get => Get<double>("Strength")!;
        set => Set("Strength", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
}

public partial class DistortionSoundEffect : SoundEffect
{
    protected internal DistortionSoundEffect(Handle handle) : base(handle) { }
    public DistortionSoundEffect() : base(Create("DistortionSoundEffect")) { }
    public DistortionSoundEffect(Instance? parent) : base(Create("DistortionSoundEffect")) => Parent = parent!;
}

public partial class DitheringEffect : LightingEffect
{
    protected internal DitheringEffect(Handle handle) : base(handle) { }
    public DitheringEffect() : base(Create("DitheringEffect")) { }
    public DitheringEffect(Instance? parent) : base(Create("DitheringEffect")) => Parent = parent!;
}

public partial class Frame : GuiObject
{
    protected internal Frame(Handle handle) : base(handle) { }
    public Frame() : base(Create("Frame")) { }
    public Frame(Instance? parent) : base(Create("Frame")) => Parent = parent!;
    public Enum.FrameStyle Style
    {
        get => Get<Enum.FrameStyle>("Style")!;
        set => Set("Style", value);
    }
}

public partial class DockWidgetPluginGui : Frame
{
    protected internal DockWidgetPluginGui(Handle handle) : base(handle) { }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool IsFocused
    {
        get => Get<bool>("IsFocused")!;
        set => Set("IsFocused", value);
    }
    public string Title
    {
        get => Get<string>("Title")!;
        set => Set("Title", value);
    }
    public bool TitleBar
    {
        get => Get<bool>("TitleBar")!;
        set => Set("TitleBar", value);
    }
    public Enum.ZIndexBehavior ZIndexBehavior
    {
        get => Get<Enum.ZIndexBehavior>("ZIndexBehavior")!;
        set => Set("ZIndexBehavior", value);
    }
    public void BindToClose(Delegate callback) => Call("BindToClose", [callback]);
    public void Close() => Call("Close", []);
}

public partial class DoubleConstrainedValue : ValueBase
{
    protected internal DoubleConstrainedValue(Handle handle) : base(handle) { }
    public DoubleConstrainedValue() : base(Create("DoubleConstrainedValue")) { }
    public DoubleConstrainedValue(Instance? parent) : base(Create("DoubleConstrainedValue")) => Parent = parent!;
    public double ConstrainedValue
    {
        get => Get<double>("ConstrainedValue")!;
        set => Set("ConstrainedValue", value);
    }
    public double MaxValue
    {
        get => Get<double>("MaxValue")!;
        set => Set("MaxValue", value);
    }
    public double MinValue
    {
        get => Get<double>("MinValue")!;
        set => Set("MinValue", value);
    }
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
}

public partial class DynamicResolutionEffect : LightingEffect
{
    protected internal DynamicResolutionEffect(Handle handle) : base(handle) { }
    public DynamicResolutionEffect() : base(Create("DynamicResolutionEffect")) { }
    public DynamicResolutionEffect(Instance? parent) : base(Create("DynamicResolutionEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect_
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class EchoSoundEffect : SoundEffect
{
    protected internal EchoSoundEffect(Handle handle) : base(handle) { }
    public EchoSoundEffect() : base(Create("EchoSoundEffect")) { }
    public EchoSoundEffect(Instance? parent) : base(Create("EchoSoundEffect")) => Parent = parent!;
}

public partial class EditableImage : Image
{
    protected internal EditableImage(Handle handle) : base(handle) { }
    public EditableImage() : base(Create("EditableImage")) { }
    public EditableImage(Instance? parent) : base(Create("EditableImage")) => Parent = parent!;
}

public partial class EditableMesh : Instance
{
    protected internal EditableMesh(Handle handle) : base(handle) { }
    public EditableMesh() : base(Create("EditableMesh")) { }
    public EditableMesh(Instance? parent) : base(Create("EditableMesh")) => Parent = parent!;
    public bool FixedSize
    {
        get => Get<bool>("FixedSize")!;
        set => Set("FixedSize", value);
    }
    public object? AddBone(string name, object? arg2 = null, CFrame? cframe = null, bool? is_virtual = null) => Call<object?>("AddBone", [name, arg2, cframe, is_virtual])!;
    public object? AddColor(Color3 color, double? alpha = null) => Call<object?>("AddColor", [color, alpha])!;
    public object? AddFace() => Call<object?>("AddFace", [])!;
    public object? AddNormal(Vector3 normal) => Call<object?>("AddNormal", [normal])!;
    public object? AddTriangle() => Call<object?>("AddTriangle", [])!;
    public object? AddUV(Vector2 uv) => Call<object?>("AddUV", [uv])!;
    public object? AddVertex(Vector3 position) => Call<object?>("AddVertex", [position])!;
    public object? BatchAdd() => Call<object?>("BatchAdd", [])!;
    public object? BatchGet() => Call<object?>("BatchGet", [])!;
    public object? BatchGetNormals() => Call<object?>("BatchGetNormals", [])!;
    public object? BatchGetPositions() => Call<object?>("BatchGetPositions", [])!;
    public object? BatchGetTriangles() => Call<object?>("BatchGetTriangles", [])!;
    public object? BatchSetNormals() => Call<object?>("BatchSetNormals", [])!;
    public object? BatchSetUVs() => Call<object?>("BatchSetUVs", [])!;
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? FindClosestPointOnSurface(Vector3 point) => Call<object?>("FindClosestPointOnSurface", [point])!;
    public object? FindClosestVertex(Vector3 point) => Call<object?>("FindClosestVertex", [point])!;
    public object? FindVerticesWithinSphere(Vector3 center, double radius) => Call<object?>("FindVerticesWithinSphere", [center, radius])!;
    public object? GetAdjacentFaces() => Call<object?>("GetAdjacentFaces", [])!;
    public object? GetAdjacentVertices() => Call<object?>("GetAdjacentVertices", [])!;
    public object? GetBoneByName(string name) => Call<object?>("GetBoneByName", [name])!;
    public object? GetBoneCFrame() => Call<object?>("GetBoneCFrame", [])!;
    public object? GetBoneIsVirtual() => Call<object?>("GetBoneIsVirtual", [])!;
    public object? GetBoneName() => Call<object?>("GetBoneName", [])!;
    public object? GetBoneParent() => Call<object?>("GetBoneParent", [])!;
    public object? GetBones() => Call<object?>("GetBones", [])!;
    public object? GetCenter() => Call<object?>("GetCenter", [])!;
    public object? GetColor() => Call<object?>("GetColor", [])!;
    public object? GetColorAlpha() => Call<object?>("GetColorAlpha", [])!;
    public object? GetColorWithAttribute() => Call<object?>("GetColorWithAttribute", [])!;
    public object? GetColors() => Call<object?>("GetColors", [])!;
    public object? GetFaceColor() => Call<object?>("GetFaceColor", [])!;
    public object? GetFaceColors() => Call<object?>("GetFaceColors", [])!;
    public object? GetFaceNormals() => Call<object?>("GetFaceNormals", [])!;
    public object? GetFaceUVs() => Call<object?>("GetFaceUVs", [])!;
    public object? GetFaceVertexIDs() => Call<object?>("GetFaceVertexIDs", [])!;
    public object? GetFaceVertices() => Call<object?>("GetFaceVertices", [])!;
    public object? GetFaceWithNormals() => Call<object?>("GetFaceWithNormals", [])!;
    public object? GetFaceWithUV() => Call<object?>("GetFaceWithUV", [])!;
    public object? GetFaces() => Call<object?>("GetFaces", [])!;
    public object? GetFacesWithAttribute() => Call<object?>("GetFacesWithAttribute", [])!;
    public object? GetFacesWithColor() => Call<object?>("GetFacesWithColor", [])!;
    public object? GetFacesWithNormal() => Call<object?>("GetFacesWithNormal", [])!;
    public object? GetFacesWithUV() => Call<object?>("GetFacesWithUV", [])!;
    public object? GetNormal() => Call<object?>("GetNormal", [])!;
    public object? GetNormals() => Call<object?>("GetNormals", [])!;
    public object? GetPosition() => Call<object?>("GetPosition", [])!;
    public object? GetSize() => Call<object?>("GetSize", [])!;
    public object? GetUV() => Call<object?>("GetUV", [])!;
    public object? GetUVs() => Call<object?>("GetUVs", [])!;
    public object? GetVertexBoneWeights() => Call<object?>("GetVertexBoneWeights", [])!;
    public object? GetVertexBones() => Call<object?>("GetVertexBones", [])!;
    public object? GetVertexColor() => Call<object?>("GetVertexColor", [])!;
    public object? GetVertexColors() => Call<object?>("GetVertexColors", [])!;
    public object? GetVertexFaceColor() => Call<object?>("GetVertexFaceColor", [])!;
    public object? GetVertexFaceNormal() => Call<object?>("GetVertexFaceNormal", [])!;
    public object? GetVertexFaceUV() => Call<object?>("GetVertexFaceUV", [])!;
    public object? GetVertexFaces() => Call<object?>("GetVertexFaces", [])!;
    public object? GetVertexNormals() => Call<object?>("GetVertexNormals", [])!;
    public object? GetVertexPosition() => Call<object?>("GetVertexPosition", [])!;
    public object? GetVertexUVs() => Call<object?>("GetVertexUVs", [])!;
    public object? GetVertexWithColor() => Call<object?>("GetVertexWithColor", [])!;
    public object? GetVertexWithUV() => Call<object?>("GetVertexWithUV", [])!;
    public object? GetVertices() => Call<object?>("GetVertices", [])!;
    public object? GetVerticesColors() => Call<object?>("GetVerticesColors", [])!;
    public object? GetVerticesNormals() => Call<object?>("GetVerticesNormals", [])!;
    public object? GetVerticesUVs() => Call<object?>("GetVerticesUVs", [])!;
    public object? GetVerticesWithAttribute() => Call<object?>("GetVerticesWithAttribute", [])!;
    public object? GetVerticesWithColor() => Call<object?>("GetVerticesWithColor", [])!;
    public object? GetVerticesWithNormal() => Call<object?>("GetVerticesWithNormal", [])!;
    public object? GetVerticesWithUV() => Call<object?>("GetVerticesWithUV", [])!;
    public object? IdDebugString() => Call<object?>("IdDebugString", [])!;
    public object? MergeVertices(double tolerance) => Call<object?>("MergeVertices", [tolerance])!;
    public object? RaycastLocal(Vector3 origin, Vector3 direction) => Call<object?>("RaycastLocal", [origin, direction])!;
    public object? RemoveBone() => Call<object?>("RemoveBone", [])!;
    public object? RemoveColor() => Call<object?>("RemoveColor", [])!;
    public object? RemoveFace() => Call<object?>("RemoveFace", [])!;
    public object? RemoveNormal() => Call<object?>("RemoveNormal", [])!;
    public object? RemoveUV() => Call<object?>("RemoveUV", [])!;
    public object? RemoveVertex() => Call<object?>("RemoveVertex", [])!;
    public object? ResetNormal() => Call<object?>("ResetNormal", [])!;
    public object? SetBoneCFrame(object? arg1, CFrame cframe) => Call<object?>("SetBoneCFrame", [arg1, cframe])!;
    public object? SetBoneCframe(object? arg1, CFrame cframe) => Call<object?>("SetBoneCframe", [arg1, cframe])!;
    public object? SetBoneIsVirtual(object? arg1, bool is_virtual) => Call<object?>("SetBoneIsVirtual", [arg1, is_virtual])!;
    public object? SetBoneName(object? arg1, string name) => Call<object?>("SetBoneName", [arg1, name])!;
    public object? SetBoneParent() => Call<object?>("SetBoneParent", [])!;
    public object? SetColor(object? arg1 = null, object? alpha = null) => Call<object?>("SetColor", [arg1, alpha])!;
    public object? SetColorAlpha(object? arg1 = null, object? alpha = null) => Call<object?>("SetColorAlpha", [arg1, alpha])!;
    public object? SetColorForVertices(object? arg1, Color3 color) => Call<object?>("SetColorForVertices", [arg1, color])!;
    public object? SetFaceColors() => Call<object?>("SetFaceColors", [])!;
    public object? SetFaceNormals() => Call<object?>("SetFaceNormals", [])!;
    public object? SetFaceUVs() => Call<object?>("SetFaceUVs", [])!;
    public object? SetFaceVertices() => Call<object?>("SetFaceVertices", [])!;
    public object? SetNormal(object? arg1, Vector3 arg2) => Call<object?>("SetNormal", [arg1, arg2])!;
    public object? SetNormalForVertices(object? arg1, Vector3 normal) => Call<object?>("SetNormalForVertices", [arg1, normal])!;
    public object? SetPosition(object? arg1, Vector3 position) => Call<object?>("SetPosition", [arg1, position])!;
    public object? SetUV(object? arg1, Vector2 arg2) => Call<object?>("SetUV", [arg1, arg2])!;
    public object? SetUVForVertices(object? arg1, Vector2 uv) => Call<object?>("SetUVForVertices", [arg1, uv])!;
    public object? SetVertexBoneWeights() => Call<object?>("SetVertexBoneWeights", [])!;
    public object? SetVertexBones() => Call<object?>("SetVertexBones", [])!;
    public object? SetVertexColor(object? arg1, Color3 color) => Call<object?>("SetVertexColor", [arg1, color])!;
    public object? SetVertexFaceColor() => Call<object?>("SetVertexFaceColor", [])!;
    public object? SetVertexFaceNormal() => Call<object?>("SetVertexFaceNormal", [])!;
    public object? SetVertexFaceUV() => Call<object?>("SetVertexFaceUV", [])!;
    public object? SetVertexNormal(object? arg1, Vector3 normal) => Call<object?>("SetVertexNormal", [arg1, normal])!;
    public object? SetVertexUV(object? arg1, Vector2 uv) => Call<object?>("SetVertexUV", [arg1, uv])!;
    public object? Triangulate() => Call<object?>("Triangulate", [])!;
}

public partial class EditableSound : Instance
{
    protected internal EditableSound(Handle handle) : base(handle) { }
    public EditableSound() : base(Create("EditableSound")) { }
    public EditableSound(Instance? parent) : base(Create("EditableSound")) => Parent = parent!;
    public double Channels
    {
        get => Get<double>("Channels")!;
        set => Set("Channels", value);
    }
    public double FrameCount
    {
        get => Get<double>("FrameCount")!;
        set => Set("FrameCount", value);
    }
    public double SampleRate
    {
        get => Get<double>("SampleRate")!;
        set => Set("SampleRate", value);
    }
    public double TimeLength
    {
        get => Get<double>("TimeLength")!;
        set => Set("TimeLength", value);
    }
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? GetSample(double start, double count, object? bytes = null) => Call<object?>("GetSample", [start, count, bytes])!;
    public object? ReadSamplesBuffer(double start, double count, object? bytes = null) => Call<object?>("ReadSamplesBuffer", [start, count, bytes])!;
    public object? Resize(double n) => Call<object?>("Resize", [n])!;
    public object? SetSample(double start, double count, object? bytes = null) => Call<object?>("SetSample", [start, count, bytes])!;
    public object? WriteSamplesBuffer(double start, double count, object? bytes = null) => Call<object?>("WriteSamplesBuffer", [start, count, bytes])!;
}

public partial class EditorService : Service
{
    protected internal EditorService(Handle handle) : base(handle) { }
}

public partial class EmissiveGIEffect : LightingEffect
{
    protected internal EmissiveGIEffect(Handle handle) : base(handle) { }
    public EmissiveGIEffect() : base(Create("EmissiveGIEffect")) { }
    public EmissiveGIEffect(Instance? parent) : base(Create("EmissiveGIEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class EncodingService : Service
{
    protected internal EncodingService(Handle handle) : base(handle) { }
    public object? Base64Decode(byte[] input) => Call<object?>("Base64Decode", [input])!;
    public object? Base64Encode(byte[] input) => Call<object?>("Base64Encode", [input])!;
    public object? CompressBuffer(byte[] input, Enum.CompressionAlgorithm item, double? level = null) => Call<object?>("CompressBuffer", [input, item, level])!;
    public object? ComputeBufferHash(object? arg1, Enum.HashAlgorithm item) => Call<object?>("ComputeBufferHash", [arg1, item])!;
    public object? ComputeStringHash(object? arg1, Enum.HashAlgorithm item) => Call<object?>("ComputeStringHash", [arg1, item])!;
    public object? DecodeBase64() => Call<object?>("DecodeBase64", [])!;
    public object? DecompressBuffer(byte[] input, Enum.CompressionAlgorithm item, double? level = null) => Call<object?>("DecompressBuffer", [input, item, level])!;
    public object? EncodeBase64() => Call<object?>("EncodeBase64", [])!;
    public object? GetDecompressedBufferSize(byte[] input, Enum.CompressionAlgorithm item, double? level = null) => Call<object?>("GetDecompressedBufferSize", [input, item, level])!;
}

public partial class EpipolarScatteringEffect : LightingEffect
{
    protected internal EpipolarScatteringEffect(Handle handle) : base(handle) { }
    public EpipolarScatteringEffect() : base(Create("EpipolarScatteringEffect")) { }
    public EpipolarScatteringEffect(Instance? parent) : base(Create("EpipolarScatteringEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class EqualizerSoundEffect : SoundEffect
{
    protected internal EqualizerSoundEffect(Handle handle) : base(handle) { }
    public EqualizerSoundEffect() : base(Create("EqualizerSoundEffect")) { }
    public EqualizerSoundEffect(Instance? parent) : base(Create("EqualizerSoundEffect")) => Parent = parent!;
}

public partial class ExampleService : Service
{
    protected internal ExampleService(Handle handle) : base(handle) { }
    public double CallCount
    {
        get => Get<double>("CallCount")!;
        set => Set("CallCount", value);
    }
    public double ParallelValue
    {
        get => Get<double>("ParallelValue")!;
        set => Set("ParallelValue", value);
    }
    public object? Add(double arg1, double arg2) => Call<object?>("Add", [arg1, arg2])!;
    public object? Echo() => Call<object?>("Echo", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? MakeColor(double arg1, double arg2, double arg3) => Call<object?>("MakeColor", [arg1, arg2, arg3])!;
}

public partial class ExportService : Service
{
    protected internal ExportService(Handle handle) : base(handle) { }
    public object? Export(object? arg1, string path) => Call<object?>("Export", [arg1, path])!;
    public object? ExportToFile(string path, string arg2) => Call<object?>("ExportToFile", [path, arg2])!;
    public object? ExportToFileSync(string path, string arg2) => Call<object?>("ExportToFileSync", [path, arg2])!;
    public object? GetExportError() => Call<object?>("GetExportError", [])!;
    public object? GetExportProgress() => Call<object?>("GetExportProgress", [])!;
    public object? ImportFile(string path) => Call<object?>("ImportFile", [path])!;
    public object? IsExporting() => Call<object?>("IsExporting", [])!;
}

public partial class ExporterService : Service
{
    protected internal ExporterService(Handle handle) : base(handle) { }
    public object? Best(params object?[] arguments) => Call<object?>("Best", arguments)!;
    public object? ExportExecutable(string kind_name, string folder, string address, double port, string game_file, string? os_name, string arch_name) => Call<object?>("ExportExecutable", [kind_name, folder, address, port, game_file, os_name, arch_name])!;
    public object? GetExportError() => Call<object?>("GetExportError", [])!;
    public object? GetExportProgress() => Call<object?>("GetExportProgress", [])!;
    public object? IsExporting() => Call<object?>("IsExporting", [])!;
    public object? None() => Call<object?>("None", [])!;
}

public partial class Filesystem : Service
{
    protected internal Filesystem(Handle handle) : base(handle) { }
    public object? CopyPath(string path, string new_parent) => Call<object?>("CopyPath", [path, new_parent])!;
    public object? CreateFile(string parent, string name) => Call<object?>("CreateFile", [parent, name])!;
    public object? CreateFolder(string parent, string name) => Call<object?>("CreateFolder", [parent, name])!;
    public object? DeleteFile(string path, string arg2) => Call<object?>("DeleteFile", [path, arg2])!;
    public object? DeletePath(string path) => Call<object?>("DeletePath", [path])!;
    public object? GetFileVersion(string path) => Call<object?>("GetFileVersion", [path])!;
    public object? HashSource(string arg1) => Call<object?>("HashSource", [arg1])!;
    public object? IsDirectory(string path) => Call<object?>("IsDirectory", [path])!;
    public object? MovePath(string path, string new_parent) => Call<object?>("MovePath", [path, new_parent])!;
    public object? PathExists(string path) => Call<object?>("PathExists", [path])!;
    public Task<object?> PollAsync(double request_id) => CallAsync<object?>("PollAsync", [request_id]);
    public object? ReadFile(string path) => Call<object?>("ReadFile", [path])!;
    public object? RenamePath(string path, string new_name) => Call<object?>("RenamePath", [path, new_name])!;
    public Task<object?> RequestAsync(string arg1, string arg2, string arg3, string arg4) => CallAsync<object?>("RequestAsync", [arg1, arg2, arg3, arg4]);
    public object? WriteFile(string path, string content) => Call<object?>("WriteFile", [path, content])!;
    public object? WriteFileAtomic(string path, string arg2) => Call<object?>("WriteFileAtomic", [path, arg2])!;
}

public partial class FilmGrainEffect : LightingEffect
{
    protected internal FilmGrainEffect(Handle handle) : base(handle) { }
    public FilmGrainEffect() : base(Create("FilmGrainEffect")) { }
    public FilmGrainEffect(Instance? parent) : base(Create("FilmGrainEffect")) => Parent = parent!;
    public double GrainSize
    {
        get => Get<double>("GrainSize")!;
        set => Set("GrainSize", value);
    }
}

public partial class FlangeSoundEffect : SoundEffect
{
    protected internal FlangeSoundEffect(Handle handle) : base(handle) { }
    public FlangeSoundEffect() : base(Create("FlangeSoundEffect")) { }
    public FlangeSoundEffect(Instance? parent) : base(Create("FlangeSoundEffect")) => Parent = parent!;
}

public partial class FogEffect : LightingEffect
{
    protected internal FogEffect(Handle handle) : base(handle) { }
    public FogEffect() : base(Create("FogEffect")) { }
    public FogEffect(Instance? parent) : base(Create("FogEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect_
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class Folder : Instance
{
    protected internal Folder(Handle handle) : base(handle) { }
    public Folder() : base(Create("Folder")) { }
    public Folder(Instance? parent) : base(Create("Folder")) => Parent = parent!;
    public Color3 IconTint
    {
        get => Get<Color3>("IconTint")!;
        set => Set("IconTint", value);
    }
}

public partial class GPUCompute : Instance
{
    protected internal GPUCompute(Handle handle) : base(handle) { }
    public GPUCompute() : base(Create("GPUCompute")) { }
    public GPUCompute(Instance? parent) : base(Create("GPUCompute")) => Parent = parent!;
    /// <summary>Alias of CreateBuffer.</summary>
    public (double?, string?) AllocateDeviceBuffer(double sizeBytes) => Call<(double?, string?)>("AllocateDeviceBuffer", [sizeBytes])!;
    /// <summary>Begins a command recording batch.</summary>
    public (bool, string?) BeginCommands() => Call<(bool, string?)>("BeginCommands", [])!;
    /// <summary>Begins a deferred compute task command batch.</summary>
    public (bool, string?) BeginTask() => Call<(bool, string?)>("BeginTask", [])!;
    /// <summary>Binds a native buffer ID or a retained Luau buffer to a shader binding.</summary>
    public (bool, string?) BindBuffer(double binding, object? dataOrBufferId = null) => Call<(bool, string?)>("BindBuffer", [binding, dataOrBufferId])!;
    /// <summary>Binds a texture to a shader binding.</summary>
    public (bool, string?) BindTexture(double binding, double textureId) => Call<(bool, string?)>("BindTexture", [binding, textureId])!;
    /// <summary>Builds a BVH for the mesh vertex and index buffers.</summary>
    public (object?, string?) BuildBVH(object? mesh = null, LuaTable? options = null) => Call<(object?, string?)>("BuildBVH", [mesh, options])!;
    /// <summary>Cancels the current recorded command batch.</summary>
    public (bool, string?) CancelCommands() => Call<(bool, string?)>("CancelCommands", [])!;
    /// <summary>Compiles a compute shader against a binding count or descriptor layout.</summary>
    public (bool, string?) CompileShader(string source, object? layout = null) => Call<(bool, string?)>("CompileShader", [source, layout])!;
    /// <summary>Copies between native buffers or retained Luau GPU buffers.</summary>
    public (bool, string?) CopyGPUBuffer(object? source = null, object? destination = null, double? sizeBytes = null, double? sourceOffsetBytes = null, double? destinationOffsetBytes = null) => Call<(bool, string?)>("CopyGPUBuffer", [source, destination, sizeBytes, sourceOffsetBytes, destinationOffsetBytes])!;
    /// <summary>Allocates a native device buffer and returns its ID.</summary>
    public (double?, string?) CreateBuffer(double sizeBytes) => Call<(double?, string?)>("CreateBuffer", [sizeBytes])!;
    /// <summary>Creates a compute shader pipeline; returns its ID on success.</summary>
    public (double?, string?) CreatePipeline(string source, object? layout = null) => Call<(double?, string?)>("CreatePipeline", [source, layout])!;
    /// <summary>Creates a native GPU texture from a descriptor table, or from width, height, pixel buffer and options.</summary>
    public (double?, string?) CreateTexture(object? optionsOrWidth = null, object? heightOrPixels = null, object? pixelsOrOptions = null, object? options = null) => Call<(double?, string?)>("CreateTexture", [optionsOrWidth, heightOrPixels, pixelsOrOptions, options])!;
    /// <summary>Destroys a device buffer by ID (for Luau buffers use ReleaseBuffer).</summary>
    public (bool, string?) DestroyBuffer(double bufferId) => Call<(bool, string?)>("DestroyBuffer", [bufferId])!;
    /// <summary>Destroys a previously created compute pipeline.</summary>
    public (bool, string?) DestroyPipeline(double pipelineId) => Call<(bool, string?)>("DestroyPipeline", [pipelineId])!;
    /// <summary>Destroys a native texture.</summary>
    public (bool, string?) DestroyTexture(double textureId) => Call<(bool, string?)>("DestroyTexture", [textureId])!;
    /// <summary>Dispatches float32 buffer arithmetic. MatrixMultiply requires rows, inner, and columns; Abs/Negate/Sqrt use only a.</summary>
    public (bool, string?) Dispatch(object? operation, byte[] a, byte[]? b = null, double? rows = null, double? inner = null, double? columns = null) => Call<(bool, string?)>("Dispatch", [operation, a, b, rows, inner, columns])!;
    /// <summary>Dispatches workgroups to the currently selected pipeline.</summary>
    public (bool, string?) DispatchShader(double x, double? y = null, double? z = null) => Call<(bool, string?)>("DispatchShader", [x, y, z])!;
    /// <summary>Writes directly to a compiled MaterialVariant sampler using a shared Vulkan renderer; returns nil and an error when unavailable.</summary>
    public (bool?, string?) DispatchTexture(MaterialVariant material, string samplerName, string shaderSource, double width, double height) => Call<(bool?, string?)>("DispatchTexture", [material, samplerName, shaderSource, width, height])!;
    /// <summary>Downloads GPU data into a previously bound Luau buffer.</summary>
    public (bool, string?) DownloadBuffer(byte[] data) => Call<(bool, string?)>("DownloadBuffer", [data])!;
    /// <summary>Fills a GPU buffer with a uint32 value.</summary>
    public (bool, string?) FillGPUBuffer(object? dataOrBufferId, double value, double? sizeBytes = null, double? offsetBytes = null) => Call<(bool, string?)>("FillGPUBuffer", [dataOrBufferId, value, sizeBytes, offsetBytes])!;
    /// <summary>Reads shader, direct texture dispatch, upload, and readback counters.</summary>
    public object? GetCacheStats() => Call<object?>("GetCacheStats", [])!;
    /// <summary>Returns compute device feature limits and supported formats; may fail with an error.</summary>
    public (object?, string?) GetCapabilities() => Call<(object?, string?)>("GetCapabilities", [])!;
    /// <summary>Creates texture handles and material parameters for a MaterialVariant or Enum.Material.</summary>
    public (object?, string?) GetMaterialTextures(object? material = null, object? options = null) => Call<(object?, string?)>("GetMaterialTextures", [material, options])!;
    /// <summary>Extracts mesh data from an accessible MeshPart or EditableMesh.</summary>
    public (object?, string?) GetMeshFromInstance(object? mesh = null) => Call<(object?, string?)>("GetMeshFromInstance", [mesh])!;
    /// <summary>Returns the number of pending asynchronous GPU tasks.</summary>
    public double GetPendingTaskCount() => Call<double>("GetPendingTaskCount", [])!;
    /// <summary>Reads queue index, dispatch count, and completion state.</summary>
    public (object?, string?) GetTaskInfo(double taskId) => Call<(object?, string?)>("GetTaskInfo", [taskId])!;
    /// <summary>Reads texture dimensions, format, and storage usage.</summary>
    public (object?, string?) GetTextureInfo(double textureId) => Call<(object?, string?)>("GetTextureInfo", [textureId])!;
    /// <summary>Returns the number of queued pipeline warmup jobs.</summary>
    public double GetWarmupPendingCount() => Call<double>("GetWarmupPendingCount", [])!;
    /// <summary>Opens the compute device if supported; returns success and an optional error.</summary>
    public (bool, string?) IsSupported() => Call<(bool, string?)>("IsSupported", [])!;
    /// <summary>Loads mesh vertex/index buffers from Content or asset path.</summary>
    public (object?, string?) LoadMesh(object? source = null, double? meshIndex = null) => Call<(object?, string?)>("LoadMesh", [source, meshIndex])!;
    /// <summary>Loads a GPU texture from an Image instance, encoded buffer, content URI, or path.</summary>
    public (double?, string?) LoadTexture(object? source = null, object? options = null) => Call<(double?, string?)>("LoadTexture", [source, options])!;
    /// <summary>Inserts a device command memory barrier.</summary>
    public (bool, string?) MemoryBarrier() => Call<(bool, string?)>("MemoryBarrier", [])!;
    /// <summary>Polls a completed arithmetic dispatch and returns the resulting float32 buffer.</summary>
    public (byte[]?, string?) Poll() => Call<(byte[]?, string?)>("Poll", [])!;
    /// <summary>Checks the active asynchronous shader dispatch.</summary>
    public (bool, string?) PollShader() => Call<(bool, string?)>("PollShader", [])!;
    /// <summary>Checks whether the specified asynchronous compute task has completed.</summary>
    public (bool, string?) PollTask(double taskId) => Call<(bool, string?)>("PollTask", [taskId])!;
    /// <summary>Queues shader pipeline warmup and returns its ticket (maximum 16 queued jobs).</summary>
    public (double?, string?) QueuePipeline(string source, object? layout = null) => Call<(double?, string?)>("QueuePipeline", [source, layout])!;
    /// <summary>Reads bytes from a native device buffer.</summary>
    public (byte[]?, string?) ReadBuffer(double bufferId, double? offsetBytes = null, double? sizeBytes = null) => Call<(byte[]?, string?)>("ReadBuffer", [bufferId, offsetBytes, sizeBytes])!;
    /// <summary>Releases a retained/bound Luau buffer and associated GPU resource.</summary>
    public (bool, string?) ReleaseBuffer(byte[] data) => Call<(bool, string?)>("ReleaseBuffer", [data])!;
    /// <summary>Sets push constant bytes for the active compute pipeline.</summary>
    public (bool, string?) SetPushConstants(byte[] bytes) => Call<(bool, string?)>("SetPushConstants", [bytes])!;
    /// <summary>Submits the recorded command batch.</summary>
    public (bool, string?) SubmitCommands() => Call<(bool, string?)>("SubmitCommands", [])!;
    /// <summary>Submits an asynchronous compute dispatch and returns the task ID.</summary>
    public (double?, string?) SubmitTask(double x, double? y = null, double? z = null) => Call<(double?, string?)>("SubmitTask", [x, y, z])!;
    /// <summary>Submits the active deferred compute task batch.</summary>
    public (double?, string?) SubmitTaskBatch() => Call<(double?, string?)>("SubmitTaskBatch", [])!;
    /// <summary>Unbinds the buffer or texture at a shader binding.</summary>
    public (bool, string?) UnbindBuffer(double binding) => Call<(bool, string?)>("UnbindBuffer", [binding])!;
    /// <summary>Uploads an already-bound Luau buffer to its associated GPU allocation.</summary>
    public (bool, string?) UploadBuffer(byte[] data) => Call<(bool, string?)>("UploadBuffer", [data])!;
    /// <summary>Selects a previously created compute pipeline.</summary>
    public (bool, string?) UsePipeline(double pipelineId) => Call<(bool, string?)>("UsePipeline", [pipelineId])!;
    /// <summary>Compiles up to four queued pipelines with a cooperative time budget.</summary>
    public object?[] WarmupPipelines(double? limit = null) => Call<object?[]>("WarmupPipelines", [limit])!;
    /// <summary>Writes a Luau buffer to a native device buffer.</summary>
    public (bool, string?) WriteBuffer(double bufferId, byte[] data, double? offsetBytes = null) => Call<(bool, string?)>("WriteBuffer", [bufferId, data, offsetBytes])!;
}

public partial class GetTextBoundsParams : Instance
{
    protected internal GetTextBoundsParams(Handle handle) : base(handle) { }
    public GetTextBoundsParams() : base(Create("GetTextBoundsParams")) { }
    public GetTextBoundsParams(Instance? parent) : base(Create("GetTextBoundsParams")) => Parent = parent!;
    public object? Font
    {
        get => Get<object?>("Font")!;
        set => Set("Font", value);
    }
    public bool RichText
    {
        get => Get<bool>("RichText")!;
        set => Set("RichText", value);
    }
    public double Size
    {
        get => Get<double>("Size")!;
        set => Set("Size", value);
    }
    public string Text
    {
        get => Get<string>("Text")!;
        set => Set("Text", value);
    }
    public double Width
    {
        get => Get<double>("Width")!;
        set => Set("Width", value);
    }
}

public partial class GitService : Service
{
    protected internal GitService(Handle handle) : base(handle) { }
    public object? Commit(string message) => Call<object?>("Commit", [message])!;
    public object? Fetch(string? remote = null) => Call<object?>("Fetch", [remote])!;
    public object? GetBranches() => Call<object?>("GetBranches", [])!;
    public object? GetCurrentBranch() => Call<object?>("GetCurrentBranch", [])!;
    public object? GetHead() => Call<object?>("GetHead", [])!;
    public object? GetLog(double? max_count = null) => Call<object?>("GetLog", [max_count])!;
    public object? GetStatus() => Call<object?>("GetStatus", [])!;
    public object? Initialize() => Call<object?>("Initialize", [])!;
    public object? IsRepository() => Call<object?>("IsRepository", [])!;
    public object? Pull() => Call<object?>("Pull", [])!;
    public object? Push(string? remote = null, string? branch = null) => Call<object?>("Push", [remote, branch])!;
    public object? Stage(string? path = null) => Call<object?>("Stage", [path])!;
    public object? StageAll() => Call<object?>("StageAll", [])!;
    public object? Unstage(string path) => Call<object?>("Unstage", [path])!;
    public object? UnstageAll() => Call<object?>("UnstageAll", [])!;
}

public partial class GroundDetector : Instance
{
    protected internal GroundDetector(Handle handle) : base(handle) { }
    public GroundDetector() : base(Create("GroundDetector")) { }
    public GroundDetector(Instance? parent) : base(Create("GroundDetector")) => Parent = parent!;
    public bool Grounded
    {
        get => Get<bool>("Grounded")!;
        set => Set("Grounded", value);
    }
    public double RestY
    {
        get => Get<double>("RestY")!;
        set => Set("RestY", value);
    }
    public double SlopeAngle
    {
        get => Get<double>("SlopeAngle")!;
        set => Set("SlopeAngle", value);
    }
    public double SnapDistance
    {
        get => Get<double>("SnapDistance")!;
        set => Set("SnapDistance", value);
    }
}

public partial class GuiButton : GuiObject
{
    protected internal GuiButton(Handle handle) : base(handle) { }
    public bool AutoButtonColor
    {
        get => Get<bool>("AutoButtonColor")!;
        set => Set("AutoButtonColor", value);
    }
    public bool Modal
    {
        get => Get<bool>("Modal")!;
        set => Set("Modal", value);
    }
    public bool Selected
    {
        get => Get<bool>("Selected")!;
        set => Set("Selected", value);
    }
    public Signal Activated
    {
        get => Get<Signal>("Activated")!;
    }
    public Signal MouseButton1Click
    {
        get => Get<Signal>("MouseButton1Click")!;
    }
    public Signal MouseButton1Down
    {
        get => Get<Signal>("MouseButton1Down")!;
    }
    public Signal MouseButton1Up
    {
        get => Get<Signal>("MouseButton1Up")!;
    }
    public Signal MouseButton2Click
    {
        get => Get<Signal>("MouseButton2Click")!;
    }
    public Signal MouseButton2Down
    {
        get => Get<Signal>("MouseButton2Down")!;
    }
    public Signal MouseButton2Up
    {
        get => Get<Signal>("MouseButton2Up")!;
    }
    public Signal SecondaryActivated
    {
        get => Get<Signal>("SecondaryActivated")!;
    }
}

public partial class GuiService : Service
{
    protected internal GuiService(Handle handle) : base(handle) { }
    public bool GuiNavigationEnabled
    {
        get => Get<bool>("GuiNavigationEnabled")!;
        set => Set("GuiNavigationEnabled", value);
    }
    public bool IsWindows
    {
        get => Get<bool>("IsWindows")!;
        set => Set("IsWindows", value);
    }
    public object? SelectedObject
    {
        get => Get<object?>("SelectedObject")!;
        set => Set("SelectedObject", value);
    }
    public object? GetGuiInset() => Call<object?>("GetGuiInset", [])!;
    public object? IsTenFootInterface() => Call<object?>("IsTenFootInterface", [])!;
    public object? Select() => Call<object?>("Select", [])!;
}

public partial class Handles : PartAdornment
{
    protected internal Handles(Handle handle) : base(handle) { }
    public Handles() : base(Create("Handles")) { }
    public Handles(Instance? parent) : base(Create("Handles")) => Parent = parent!;
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Dragging
    {
        get => Get<bool>("Dragging")!;
        set => Set("Dragging", value);
    }
    public object? Faces
    {
        get => Get<object?>("Faces")!;
        set => Set("Faces", value);
    }
    public bool Hovered
    {
        get => Get<bool>("Hovered")!;
        set => Set("Hovered", value);
    }
    public double Snap
    {
        get => Get<double>("Snap")!;
        set => Set("Snap", value);
    }
    public object? Style
    {
        get => Get<object?>("Style")!;
        set => Set("Style", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
    public Signal MouseButton1Down
    {
        get => Get<Signal>("MouseButton1Down")!;
    }
    public Signal MouseButton1Up
    {
        get => Get<Signal>("MouseButton1Up")!;
    }
    public Signal MouseDrag
    {
        get => Get<Signal>("MouseDrag")!;
    }
    public object? HitTest(params object?[] arguments) => Call<object?>("HitTest", arguments)!;
}

public partial class Highlight : Instance
{
    protected internal Highlight(Handle handle) : base(handle) { }
    public Highlight() : base(Create("Highlight")) { }
    public Highlight(Instance? parent) : base(Create("Highlight")) => Parent = parent!;
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public object? DepthMode
    {
        get => Get<object?>("DepthMode")!;
        set => Set("DepthMode", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public Color3 FillColor
    {
        get => Get<Color3>("FillColor")!;
        set => Set("FillColor", value);
    }
    public double FillTransparency
    {
        get => Get<double>("FillTransparency")!;
        set => Set("FillTransparency", value);
    }
    public Color3 OutlineColor
    {
        get => Get<Color3>("OutlineColor")!;
        set => Set("OutlineColor", value);
    }
    public double OutlineTransparency
    {
        get => Get<double>("OutlineTransparency")!;
        set => Set("OutlineTransparency", value);
    }
}

public partial class HingeConstraint : Constraint
{
    protected internal HingeConstraint(Handle handle) : base(handle) { }
    public HingeConstraint() : base(Create("HingeConstraint")) { }
    public HingeConstraint(Instance? parent) : base(Create("HingeConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public object? ActuatorType
    {
        get => Get<object?>("ActuatorType")!;
        set => Set("ActuatorType", value);
    }
    public double AngularResponsiveness
    {
        get => Get<double>("AngularResponsiveness")!;
        set => Set("AngularResponsiveness", value);
    }
    public double AngularSpeed
    {
        get => Get<double>("AngularSpeed")!;
        set => Set("AngularSpeed", value);
    }
    public double AngularVelocity
    {
        get => Get<double>("AngularVelocity")!;
        set => Set("AngularVelocity", value);
    }
    public BrickColor Color
    {
        get => Get<BrickColor>("Color")!;
        set => Set("Color", value);
    }
    public double CurrentAngle
    {
        get => Get<double>("CurrentAngle")!;
        set => Set("CurrentAngle", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double MotorMaxAcceleration
    {
        get => Get<double>("MotorMaxAcceleration")!;
        set => Set("MotorMaxAcceleration", value);
    }
    public double MotorMaxTorque
    {
        get => Get<double>("MotorMaxTorque")!;
        set => Set("MotorMaxTorque", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double ServoMaxTorque
    {
        get => Get<double>("ServoMaxTorque")!;
        set => Set("ServoMaxTorque", value);
    }
    public bool SoftlockServoUponReachingTarget
    {
        get => Get<bool>("SoftlockServoUponReachingTarget")!;
        set => Set("SoftlockServoUponReachingTarget", value);
    }
    public double TargetAngle
    {
        get => Get<double>("TargetAngle")!;
        set => Set("TargetAngle", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
}

public partial class HingeConstraint2D : Constraint2D
{
    protected internal HingeConstraint2D(Handle handle) : base(handle) { }
    public HingeConstraint2D() : base(Create("HingeConstraint2D")) { }
    public HingeConstraint2D(Instance? parent) : base(Create("HingeConstraint2D")) => Parent = parent!;
}

public partial class HttpService : Service
{
    protected internal HttpService(Handle handle) : base(handle) { }
    public bool AllowPrivateNetwork
    {
        get => Get<bool>("AllowPrivateNetwork")!;
        set => Set("AllowPrivateNetwork", value);
    }
    public bool HttpEnabled
    {
        get => Get<bool>("HttpEnabled")!;
        set => Set("HttpEnabled", value);
    }
    public object? CreateWebStreamClient() => Call<object?>("CreateWebStreamClient", [])!;
    public string GenerateGUID(bool? bracketed = null) => Call<string>("GenerateGUID", [bracketed])!;
    /// <summary>Requires HTTP script permission.</summary>
    public Task<string> GetAsync(string url) => CallAsync<string>("GetAsync", [url]);
    public Content GetImageBytes(string url, LuaTable? headers = null) => Call<Content>("GetImageBytes", [url, headers])!;
    public Task<object?> GetImageBytesAsync(string arg1) => CallAsync<object?>("GetImageBytesAsync", [arg1]);
    public object? JSONDecode(string encoded) => Call<object?>("JSONDecode", [encoded])!;
    public string JSONEncode(object? value = null) => Call<string>("JSONEncode", [value])!;
    /// <summary>Requires trusted editor permissions.</summary>
    public void OpenLink(string url) => Call("OpenLink", [url]);
    /// <summary>Requires trusted editor permissions.</summary>
    public void OpenURL(string url) => Call("OpenURL", [url]);
    public Task<string> PostAsync(string url, string body, string? contentType = null) => CallAsync<string>("PostAsync", [url, body, contentType]);
    public Task<object?> RequestAsync(object? request = null) => CallAsync<object?>("RequestAsync", [request]);
    public string UrlDecode(string encoded) => Call<string>("UrlDecode", [encoded])!;
    public string UrlEncode(string value) => Call<string>("UrlEncode", [value])!;
}

public partial class Humanoid : Instance
{
    protected internal Humanoid(Handle handle) : base(handle) { }
    public Humanoid() : base(Create("Humanoid")) { }
    public Humanoid(Instance? parent) : base(Create("Humanoid")) => Parent = parent!;
    public bool AutoJumpEnabled
    {
        get => Get<bool>("AutoJumpEnabled")!;
        set => Set("AutoJumpEnabled", value);
    }
    public bool AutoRotate
    {
        get => Get<bool>("AutoRotate")!;
        set => Set("AutoRotate", value);
    }
    public bool BreakJointsOnDeath
    {
        get => Get<bool>("BreakJointsOnDeath")!;
        set => Set("BreakJointsOnDeath", value);
    }
    public object? CameraOffset
    {
        get => Get<object?>("CameraOffset")!;
        set => Set("CameraOffset", value);
    }
    public object? DisplayDistanceType
    {
        get => Get<object?>("DisplayDistanceType")!;
        set => Set("DisplayDistanceType", value);
    }
    public string DisplayName
    {
        get => Get<string>("DisplayName")!;
        set => Set("DisplayName", value);
    }
    public bool EvaluateStateMachine
    {
        get => Get<bool>("EvaluateStateMachine")!;
        set => Set("EvaluateStateMachine", value);
    }
    public object? FloorMaterial
    {
        get => Get<object?>("FloorMaterial")!;
        set => Set("FloorMaterial", value);
    }
    public double Health
    {
        get => Get<double>("Health")!;
        set => Set("Health", value);
    }
    public double HealthDisplayDistance
    {
        get => Get<double>("HealthDisplayDistance")!;
        set => Set("HealthDisplayDistance", value);
    }
    public double HipHeight
    {
        get => Get<double>("HipHeight")!;
        set => Set("HipHeight", value);
    }
    public string HumanoidStateType
    {
        get => Get<string>("HumanoidStateType")!;
        set => Set("HumanoidStateType", value);
    }
    public double JumpHeight
    {
        get => Get<double>("JumpHeight")!;
        set => Set("JumpHeight", value);
    }
    public double JumpPower
    {
        get => Get<double>("JumpPower")!;
        set => Set("JumpPower", value);
    }
    public double MaxHealth
    {
        get => Get<double>("MaxHealth")!;
        set => Set("MaxHealth", value);
    }
    public object? MoveDirection
    {
        get => Get<object?>("MoveDirection")!;
        set => Set("MoveDirection", value);
    }
    public double NameDisplayDistance
    {
        get => Get<double>("NameDisplayDistance")!;
        set => Set("NameDisplayDistance", value);
    }
    public bool PlatformStand
    {
        get => Get<bool>("PlatformStand")!;
        set => Set("PlatformStand", value);
    }
    public bool RequiresNeck
    {
        get => Get<bool>("RequiresNeck")!;
        set => Set("RequiresNeck", value);
    }
    public object? RigType
    {
        get => Get<object?>("RigType")!;
        set => Set("RigType", value);
    }
    public object? RootPart
    {
        get => Get<object?>("RootPart")!;
        set => Set("RootPart", value);
    }
    public object? SeatPart
    {
        get => Get<object?>("SeatPart")!;
        set => Set("SeatPart", value);
    }
    public bool Sit
    {
        get => Get<bool>("Sit")!;
        set => Set("Sit", value);
    }
    public bool UseJumpPower
    {
        get => Get<bool>("UseJumpPower")!;
        set => Set("UseJumpPower", value);
    }
    public double WalkSpeed
    {
        get => Get<double>("WalkSpeed")!;
        set => Set("WalkSpeed", value);
    }
    public object? WalkToPart
    {
        get => Get<object?>("WalkToPart")!;
        set => Set("WalkToPart", value);
    }
    public object? WalkToPoint
    {
        get => Get<object?>("WalkToPoint")!;
        set => Set("WalkToPoint", value);
    }
    public Signal Climbing
    {
        get => Get<Signal>("Climbing")!;
    }
    public Signal Died
    {
        get => Get<Signal>("Died")!;
    }
    public Signal FallingDown
    {
        get => Get<Signal>("FallingDown")!;
    }
    public Signal FreeFalling
    {
        get => Get<Signal>("FreeFalling")!;
    }
    public Signal GettingUp
    {
        get => Get<Signal>("GettingUp")!;
    }
    public Signal HealthChanged
    {
        get => Get<Signal>("HealthChanged")!;
    }
    public Signal Jumping
    {
        get => Get<Signal>("Jumping")!;
    }
    public Signal MoveToFinished
    {
        get => Get<Signal>("MoveToFinished")!;
    }
    public Signal PlatformStanding
    {
        get => Get<Signal>("PlatformStanding")!;
    }
    public Signal Ragdoll
    {
        get => Get<Signal>("Ragdoll")!;
    }
    public Signal Running
    {
        get => Get<Signal>("Running")!;
    }
    public Signal Seated
    {
        get => Get<Signal>("Seated")!;
    }
    public Signal StateChanged
    {
        get => Get<Signal>("StateChanged")!;
    }
    public Signal StateEnabledChanged
    {
        get => Get<Signal>("StateEnabledChanged")!;
    }
    public Signal Swimming
    {
        get => Get<Signal>("Swimming")!;
    }
    public void ChangeState(object? state = null) => Call("ChangeState", [state]);
    public object? EquipTool() => Call<object?>("EquipTool", [])!;
    public object? GetMoveVelocity() => Call<object?>("GetMoveVelocity", [])!;
    public object? GetPlayingAnimationTracks() => Call<object?>("GetPlayingAnimationTracks", [])!;
    public string? GetState() => Call<string?>("GetState", [])!;
    public bool GetStateEnabled(object? state = null) => Call<bool>("GetStateEnabled", [state])!;
    public bool Jump() => Call<bool>("Jump", [])!;
    public object? LoadAnimation() => Call<object?>("LoadAnimation", [])!;
    public bool Move(Vector3 direction) => Call<bool>("Move", [direction])!;
    public bool MoveTo(Vector3 position) => Call<bool>("MoveTo", [position])!;
    public void SetStateEnabled(object? state, bool enabled) => Call("SetStateEnabled", [state, enabled]);
    public void TakeDamage(double damage) => Call("TakeDamage", [damage]);
    public object? UnequipTools() => Call<object?>("UnequipTools", [])!;
    public bool WalkTo(Vector3 position) => Call<bool>("WalkTo", [position])!;
}

public partial class IconService : Service
{
    protected internal IconService(Handle handle) : base(handle) { }
    public object? LoadIconPack(string name, string directory) => Call<object?>("LoadIconPack", [name, directory])!;
    public object? RegisterIconPack(string name) => Call<object?>("RegisterIconPack", [name])!;
    public object? ResetIconPack() => Call<object?>("ResetIconPack", [])!;
    public object? SetIconPack(string arg1) => Call<object?>("SetIconPack", [arg1])!;
    public object? UnregisterIconPack(string arg1) => Call<object?>("UnregisterIconPack", [arg1])!;
}

public partial class ImageButton : GuiButton
{
    protected internal ImageButton(Handle handle) : base(handle) { }
    public ImageButton() : base(Create("ImageButton")) { }
    public ImageButton(Instance? parent) : base(Create("ImageButton")) => Parent = parent!;
    public ImageSource Image
    {
        get => Get<ImageSource>("Image")!;
        set => Set("Image", value);
    }
    public object? ImageColor3
    {
        get => Get<object?>("ImageColor3")!;
        set => Set("ImageColor3", value);
    }
    public object? ImageContent
    {
        get => Get<object?>("ImageContent")!;
        set => Set("ImageContent", value);
    }
    public object? ImageRectOffset
    {
        get => Get<object?>("ImageRectOffset")!;
        set => Set("ImageRectOffset", value);
    }
    public object? ImageRectSize
    {
        get => Get<object?>("ImageRectSize")!;
        set => Set("ImageRectSize", value);
    }
    public object? ImageTransparency
    {
        get => Get<object?>("ImageTransparency")!;
        set => Set("ImageTransparency", value);
    }
    public object? IsLoaded
    {
        get => Get<object?>("IsLoaded")!;
        set => Set("IsLoaded", value);
    }
    public object? ResampleMode
    {
        get => Get<object?>("ResampleMode")!;
        set => Set("ResampleMode", value);
    }
    public object? ScaleType
    {
        get => Get<object?>("ScaleType")!;
        set => Set("ScaleType", value);
    }
    public object? SliceCenter
    {
        get => Get<object?>("SliceCenter")!;
        set => Set("SliceCenter", value);
    }
    public object? SliceScale
    {
        get => Get<object?>("SliceScale")!;
        set => Set("SliceScale", value);
    }
    public object? TileSize
    {
        get => Get<object?>("TileSize")!;
        set => Set("TileSize", value);
    }
}

public partial class ImageLabel : GuiObject
{
    protected internal ImageLabel(Handle handle) : base(handle) { }
    public ImageLabel() : base(Create("ImageLabel")) { }
    public ImageLabel(Instance? parent) : base(Create("ImageLabel")) => Parent = parent!;
    public ImageSource Image
    {
        get => Get<ImageSource>("Image")!;
        set => Set("Image", value);
    }
    public Color3 ImageColor3
    {
        get => Get<Color3>("ImageColor3")!;
        set => Set("ImageColor3", value);
    }
    public object? ImageContent
    {
        get => Get<object?>("ImageContent")!;
        set => Set("ImageContent", value);
    }
    public Vector2 ImageRectOffset
    {
        get => Get<Vector2>("ImageRectOffset")!;
        set => Set("ImageRectOffset", value);
    }
    public Vector2 ImageRectSize
    {
        get => Get<Vector2>("ImageRectSize")!;
        set => Set("ImageRectSize", value);
    }
    public double ImageTransparency
    {
        get => Get<double>("ImageTransparency")!;
        set => Set("ImageTransparency", value);
    }
    public bool IsLoaded
    {
        get => Get<bool>("IsLoaded")!;
        set => Set("IsLoaded", value);
    }
    public object? ResampleMode
    {
        get => Get<object?>("ResampleMode")!;
        set => Set("ResampleMode", value);
    }
    public object? ResamplerMode
    {
        get => Get<object?>("ResamplerMode")!;
        set => Set("ResamplerMode", value);
    }
    public object? ScaleType
    {
        get => Get<object?>("ScaleType")!;
        set => Set("ScaleType", value);
    }
    public Rect SliceCenter
    {
        get => Get<Rect>("SliceCenter")!;
        set => Set("SliceCenter", value);
    }
    public double SliceScale
    {
        get => Get<double>("SliceScale")!;
        set => Set("SliceScale", value);
    }
    public Vector2 TileOffset
    {
        get => Get<Vector2>("TileOffset")!;
        set => Set("TileOffset", value);
    }
    public UDim2 TileSize
    {
        get => Get<UDim2>("TileSize")!;
        set => Set("TileSize", value);
    }
}

public partial class InputObject : Instance
{
    protected internal InputObject(Handle handle) : base(handle) { }
    public object? Delta
    {
        get => Get<object?>("Delta")!;
        set => Set("Delta", value);
    }
    public object? KeyCode
    {
        get => Get<object?>("KeyCode")!;
        set => Set("KeyCode", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public object? UserInputState
    {
        get => Get<object?>("UserInputState")!;
        set => Set("UserInputState", value);
    }
    public object? UserInputType
    {
        get => Get<object?>("UserInputType")!;
        set => Set("UserInputType", value);
    }
    public object? IsModifierKeyDown(params object?[] arguments) => Call<object?>("IsModifierKeyDown", arguments)!;
}

public partial class InsertService : Service
{
    protected internal InsertService(Handle handle) : base(handle) { }
    public Task<object?> CreateMeshPartAsync(params object?[] arguments) => CallAsync<object?>("CreateMeshPartAsync", arguments);
}

public partial class InstancedModel : Model
{
    protected internal InstancedModel(Handle handle) : base(handle) { }
    public InstancedModel() : base(Create("InstancedModel")) { }
    public InstancedModel(Instance? parent) : base(Create("InstancedModel")) => Parent = parent!;
    public bool PhysicsEnabled
    {
        get => Get<bool>("PhysicsEnabled")!;
        set => Set("PhysicsEnabled", value);
    }
}

public partial class IntConstrainedValue : ValueBase
{
    protected internal IntConstrainedValue(Handle handle) : base(handle) { }
    public IntConstrainedValue() : base(Create("IntConstrainedValue")) { }
    public IntConstrainedValue(Instance? parent) : base(Create("IntConstrainedValue")) => Parent = parent!;
    public double ConstrainedValue
    {
        get => Get<double>("ConstrainedValue")!;
        set => Set("ConstrainedValue", value);
    }
    public double MaxValue
    {
        get => Get<double>("MaxValue")!;
        set => Set("MaxValue", value);
    }
    public double MinValue
    {
        get => Get<double>("MinValue")!;
        set => Set("MinValue", value);
    }
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
}

public partial class IntValue : ValueBase
{
    protected internal IntValue(Handle handle) : base(handle) { }
    public IntValue() : base(Create("IntValue")) { }
    public IntValue(Instance? parent) : base(Create("IntValue")) => Parent = parent!;
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
}

public partial class Part : BasePart
{
    protected internal Part(Handle handle) : base(handle) { }
    public Part() : base(Create("Part")) { }
    public Part(Instance? parent) : base(Create("Part")) => Parent = parent!;
    public new void ApplyAngularImpulse(Vector3 impulse) => Call("ApplyAngularImpulse", [impulse]);
    public new void ApplyImpulse(Vector3 impulse) => Call("ApplyImpulse", [impulse]);
    public new void ApplyImpulseAtPosition(Vector3 impulse, Vector3 position) => Call("ApplyImpulseAtPosition", [impulse, position]);
    public new bool CanCollideWith(BasePart other) => Call<bool>("CanCollideWith", [other])!;
    public new BasePart[] GetConnectedParts(bool? recursive = null) => Call<BasePart[]>("GetConnectedParts", [recursive])!;
    public new object? GetJoints() => Call<object?>("GetJoints", [])!;
    public new double GetMass() => Call<double>("GetMass", [])!;
    public new object? GetNoCollisionConstraints() => Call<object?>("GetNoCollisionConstraints", [])!;
    public new CFrame GetPivot() => Call<CFrame>("GetPivot", [])!;
    public new Vector3 GetVelocityAtPosition(Vector3 position) => Call<Vector3>("GetVelocityAtPosition", [position])!;
    public new Task<object?> IntersectAsync() => CallAsync<object?>("IntersectAsync", []);
    public new bool IsGrounded() => Call<bool>("IsGrounded", [])!;
    public object? MakeJoints() => Call<object?>("MakeJoints", [])!;
    public object? Negate() => Call<object?>("Negate", [])!;
    public new void PivotTo(CFrame cframe) => Call("PivotTo", [cframe]);
    public new Task<object?> SubtractAsync() => CallAsync<object?>("SubtractAsync", []);
    public new Task<object?> UnionAsync() => CallAsync<object?>("UnionAsync", []);
}

public partial class MeshPart : Part
{
    protected internal MeshPart(Handle handle) : base(handle) { }
    public MeshPart() : base(Create("MeshPart")) { }
    public MeshPart(Instance? parent) : base(Create("MeshPart")) => Parent = parent!;
    public object? CollisionFidelity
    {
        get => Get<object?>("CollisionFidelity")!;
        set => Set("CollisionFidelity", value);
    }
    public bool DoubleSided
    {
        get => Get<bool>("DoubleSided")!;
        set => Set("DoubleSided", value);
    }
    public Enum.FluidFidelity FluidFidelityInternal
    {
        get => Get<Enum.FluidFidelity>("FluidFidelityInternal")!;
        set => Set("FluidFidelityInternal", value);
    }
    public bool HasJointOffset
    {
        get => Get<bool>("HasJointOffset")!;
        set => Set("HasJointOffset", value);
    }
    public bool HasSkinnedMesh
    {
        get => Get<bool>("HasSkinnedMesh")!;
        set => Set("HasSkinnedMesh", value);
    }
    public bool InertiaMigrated
    {
        get => Get<bool>("InertiaMigrated")!;
        set => Set("InertiaMigrated", value);
    }
    public Vector3 InitialSize
    {
        get => Get<Vector3>("InitialSize")!;
        set => Set("InitialSize", value);
    }
    public Vector3 JointOffset
    {
        get => Get<Vector3>("JointOffset")!;
        set => Set("JointOffset", value);
    }
    public object? MeshContent
    {
        get => Get<object?>("MeshContent")!;
        set => Set("MeshContent", value);
    }
    public string MeshId
    {
        get => Get<string>("MeshId")!;
        set => Set("MeshId", value);
    }
    public double MeshIndex
    {
        get => Get<double>("MeshIndex")!;
        set => Set("MeshIndex", value);
    }
    public string PhysicsData
    {
        get => Get<string>("PhysicsData")!;
        set => Set("PhysicsData", value);
    }
    public object? RenderFidelity
    {
        get => Get<object?>("RenderFidelity")!;
        set => Set("RenderFidelity", value);
    }
    public string TextureID
    {
        get => Get<string>("TextureID")!;
        set => Set("TextureID", value);
    }
    public string TextureId
    {
        get => Get<string>("TextureId")!;
        set => Set("TextureId", value);
    }
    public Vector3 UnscaledCofm
    {
        get => Get<Vector3>("UnscaledCofm")!;
        set => Set("UnscaledCofm", value);
    }
    public Vector3 UnscaledVolInertiaDiags
    {
        get => Get<Vector3>("UnscaledVolInertiaDiags")!;
        set => Set("UnscaledVolInertiaDiags", value);
    }
    public Vector3 UnscaledVolInertiaOffDiags
    {
        get => Get<Vector3>("UnscaledVolInertiaOffDiags")!;
        set => Set("UnscaledVolInertiaOffDiags", value);
    }
    public double UnscaledVolume
    {
        get => Get<double>("UnscaledVolume")!;
        set => Set("UnscaledVolume", value);
    }
    public bool UsePartColor
    {
        get => Get<bool>("UsePartColor")!;
        set => Set("UsePartColor", value);
    }
    public double VertexCount
    {
        get => Get<double>("VertexCount")!;
        set => Set("VertexCount", value);
    }
    public new object? ApplyImpulse(Vector3 impulse) => Call<object?>("ApplyImpulse", [impulse])!;
    public object? GetAnimationClips() => Call<object?>("GetAnimationClips", [])!;
    public object? GetBoneBindTransform() => Call<object?>("GetBoneBindTransform", [])!;
    public object? GetBoneNames() => Call<object?>("GetBoneNames", [])!;
    public object? GetBoneParent() => Call<object?>("GetBoneParent", [])!;
    public object? GetBoneTransform() => Call<object?>("GetBoneTransform", [])!;
    public object? GetBoneWorldCFrame() => Call<object?>("GetBoneWorldCFrame", [])!;
    public object? GetBoneWorldCFrames() => Call<object?>("GetBoneWorldCFrames", [])!;
    public object? GetMeshBounds() => Call<object?>("GetMeshBounds", [])!;
    public object? GetMeshContent() => Call<object?>("GetMeshContent", [])!;
    public object? SetBoneTransform() => Call<object?>("SetBoneTransform", [])!;
    public object? SetBoneTransforms() => Call<object?>("SetBoneTransforms", [])!;
    public object? SetMeshContent(Content content) => Call<object?>("SetMeshContent", [content])!;
}

public partial class PartOperation : MeshPart
{
    protected internal PartOperation(Handle handle) : base(handle) { }
    public new object? UsePartColor
    {
        get => Get<object?>("UsePartColor")!;
        set => Set("UsePartColor", value);
    }
}

public partial class IntersectOperation : PartOperation
{
    protected internal IntersectOperation(Handle handle) : base(handle) { }
}

public partial class JointInstance : Instance
{
    protected internal JointInstance(Handle handle) : base(handle) { }
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public CFrame C0
    {
        get => Get<CFrame>("C0")!;
        set => Set("C0", value);
    }
    public CFrame C1
    {
        get => Get<CFrame>("C1")!;
        set => Set("C1", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Part0
    {
        get => Get<object?>("Part0")!;
        set => Set("Part0", value);
    }
    public object? Part1
    {
        get => Get<object?>("Part1")!;
        set => Set("Part1", value);
    }
}

public partial class Keyframe : Instance
{
    protected internal Keyframe(Handle handle) : base(handle) { }
    public Keyframe() : base(Create("Keyframe")) { }
    public Keyframe(Instance? parent) : base(Create("Keyframe")) => Parent = parent!;
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public object? AddMarker() => Call<object?>("AddMarker", [])!;
    public object? AddPose() => Call<object?>("AddPose", [])!;
    public object? GetMarkers() => Call<object?>("GetMarkers", [])!;
    public object? GetPoses() => Call<object?>("GetPoses", [])!;
    public object? RemoveMarker() => Call<object?>("RemoveMarker", [])!;
    public object? RemovePose() => Call<object?>("RemovePose", [])!;
}

public partial class KeyframeMarker : Instance
{
    protected internal KeyframeMarker(Handle handle) : base(handle) { }
    public KeyframeMarker() : base(Create("KeyframeMarker")) { }
    public KeyframeMarker(Instance? parent) : base(Create("KeyframeMarker")) => Parent = parent!;
    public string Value
    {
        get => Get<string>("Value")!;
        set => Set("Value", value);
    }
}

public partial class KeyframeSequence : AnimationClip
{
    protected internal KeyframeSequence(Handle handle) : base(handle) { }
    public KeyframeSequence() : base(Create("KeyframeSequence")) { }
    public KeyframeSequence(Instance? parent) : base(Create("KeyframeSequence")) => Parent = parent!;
    public object? AddKeyframe() => Call<object?>("AddKeyframe", [])!;
    public object? GetKeyframes() => Call<object?>("GetKeyframes", [])!;
    public object? RemoveKeyframe() => Call<object?>("RemoveKeyframe", [])!;
}

public partial class KinemiumService : Service
{
    protected internal KinemiumService(Handle handle) : base(handle) { }
    public string ApiHomeserver
    {
        get => Get<string>("ApiHomeserver")!;
        set => Set("ApiHomeserver", value);
    }
    public bool HasApiToken
    {
        get => Get<bool>("HasApiToken")!;
        set => Set("HasApiToken", value);
    }
    public object? ClearApiToken() => Call<object?>("ClearApiToken", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? Request(string arg1, string arg2) => Call<object?>("Request", [arg1, arg2])!;
    public object? UseApiToken(string homeserver, string token) => Call<object?>("UseApiToken", [homeserver, token])!;
}

public partial class LensFlareEffect : LightingEffect
{
    protected internal LensFlareEffect(Handle handle) : base(handle) { }
    public LensFlareEffect() : base(Create("LensFlareEffect")) { }
    public LensFlareEffect(Instance? parent) : base(Create("LensFlareEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class Light : Instance
{
    protected internal Light(Handle handle) : base(handle) { }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public string Cookie
    {
        get => Get<string>("Cookie")!;
        set => Set("Cookie", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string IESProfile
    {
        get => Get<string>("IESProfile")!;
        set => Set("IESProfile", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public bool Shadows
    {
        get => Get<bool>("Shadows")!;
        set => Set("Shadows", value);
    }
}

public partial class Lighting : Service
{
    protected internal Lighting(Handle handle) : base(handle) { }
    public bool AdaptiveShadowResolution
    {
        get => Get<bool>("AdaptiveShadowResolution")!;
        set => Set("AdaptiveShadowResolution", value);
    }
    public Color3 Ambient
    {
        get => Get<Color3>("Ambient")!;
        set => Set("Ambient", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public double ClockTime
    {
        get => Get<double>("ClockTime")!;
        set => Set("ClockTime", value);
    }
    public Color3 ColorShift_Bottom
    {
        get => Get<Color3>("ColorShift_Bottom")!;
        set => Set("ColorShift_Bottom", value);
    }
    public Color3 ColorShift_Top
    {
        get => Get<Color3>("ColorShift_Top")!;
        set => Set("ColorShift_Top", value);
    }
    public bool DynamicResolution
    {
        get => Get<bool>("DynamicResolution")!;
        set => Set("DynamicResolution", value);
    }
    public double EnvironmentDiffuseScale
    {
        get => Get<double>("EnvironmentDiffuseScale")!;
        set => Set("EnvironmentDiffuseScale", value);
    }
    public double EnvironmentSpecularScale
    {
        get => Get<double>("EnvironmentSpecularScale")!;
        set => Set("EnvironmentSpecularScale", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public Enum.RolloutState ExtendLightRangeTo120
    {
        get => Get<Enum.RolloutState>("ExtendLightRangeTo120")!;
        set => Set("ExtendLightRangeTo120", value);
    }
    public Color3 FogColor
    {
        get => Get<Color3>("FogColor")!;
        set => Set("FogColor", value);
    }
    public double FogEnd
    {
        get => Get<double>("FogEnd")!;
        set => Set("FogEnd", value);
    }
    public double FogStart
    {
        get => Get<double>("FogStart")!;
        set => Set("FogStart", value);
    }
    public double GeographicLatitude
    {
        get => Get<double>("GeographicLatitude")!;
        set => Set("GeographicLatitude", value);
    }
    public bool GlobalShadows
    {
        get => Get<bool>("GlobalShadows")!;
        set => Set("GlobalShadows", value);
    }
    public Enum.LightAttenuationMode LightAttenuationMode
    {
        get => Get<Enum.LightAttenuationMode>("LightAttenuationMode")!;
        set => Set("LightAttenuationMode", value);
    }
    public Enum.LightingStyle LightingStyle
    {
        get => Get<Enum.LightingStyle>("LightingStyle")!;
        set => Set("LightingStyle", value);
    }
    public Color3 OutdoorAmbient
    {
        get => Get<Color3>("OutdoorAmbient")!;
        set => Set("OutdoorAmbient", value);
    }
    public bool Outlines
    {
        get => Get<bool>("Outlines")!;
        set => Set("Outlines", value);
    }
    public bool PrioritizeLightingQuality
    {
        get => Get<bool>("PrioritizeLightingQuality")!;
        set => Set("PrioritizeLightingQuality", value);
    }
    public Enum.QualityPreset QualityPreset
    {
        get => Get<Enum.QualityPreset>("QualityPreset")!;
        set => Set("QualityPreset", value);
    }
    public double ResolutionScale
    {
        get => Get<double>("ResolutionScale")!;
        set => Set("ResolutionScale", value);
    }
    public double ShadowBias
    {
        get => Get<double>("ShadowBias")!;
        set => Set("ShadowBias", value);
    }
    public double ShadowBulbRadius
    {
        get => Get<double>("ShadowBulbRadius")!;
        set => Set("ShadowBulbRadius", value);
    }
    public double ShadowCascadeSplitLambda
    {
        get => Get<double>("ShadowCascadeSplitLambda")!;
        set => Set("ShadowCascadeSplitLambda", value);
    }
    public double ShadowCascades
    {
        get => Get<double>("ShadowCascades")!;
        set => Set("ShadowCascades", value);
    }
    public double ShadowContactDistance
    {
        get => Get<double>("ShadowContactDistance")!;
        set => Set("ShadowContactDistance", value);
    }
    public bool ShadowContactShadows
    {
        get => Get<bool>("ShadowContactShadows")!;
        set => Set("ShadowContactShadows", value);
    }
    public double ShadowContactSteps
    {
        get => Get<double>("ShadowContactSteps")!;
        set => Set("ShadowContactSteps", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double ShadowFarHint
    {
        get => Get<double>("ShadowFarHint")!;
        set => Set("ShadowFarHint", value);
    }
    public bool ShadowLiSPSM
    {
        get => Get<bool>("ShadowLiSPSM")!;
        set => Set("ShadowLiSPSM", value);
    }
    public double ShadowMapSize
    {
        get => Get<double>("ShadowMapSize")!;
        set => Set("ShadowMapSize", value);
    }
    public double ShadowNearHint
    {
        get => Get<double>("ShadowNearHint")!;
        set => Set("ShadowNearHint", value);
    }
    public double ShadowNormalBias
    {
        get => Get<double>("ShadowNormalBias")!;
        set => Set("ShadowNormalBias", value);
    }
    public double ShadowPCSSMaxPenumbraRatio
    {
        get => Get<double>("ShadowPCSSMaxPenumbraRatio")!;
        set => Set("ShadowPCSSMaxPenumbraRatio", value);
    }
    public double ShadowPCSSMaxSearchRadius
    {
        get => Get<double>("ShadowPCSSMaxSearchRadius")!;
        set => Set("ShadowPCSSMaxSearchRadius", value);
    }
    public double ShadowPenumbraRatioScale
    {
        get => Get<double>("ShadowPenumbraRatioScale")!;
        set => Set("ShadowPenumbraRatioScale", value);
    }
    public double ShadowPenumbraScale
    {
        get => Get<double>("ShadowPenumbraScale")!;
        set => Set("ShadowPenumbraScale", value);
    }
    public double ShadowPolygonOffsetConstant
    {
        get => Get<double>("ShadowPolygonOffsetConstant")!;
        set => Set("ShadowPolygonOffsetConstant", value);
    }
    public double ShadowPolygonOffsetSlope
    {
        get => Get<double>("ShadowPolygonOffsetSlope")!;
        set => Set("ShadowPolygonOffsetSlope", value);
    }
    public double ShadowSoftness
    {
        get => Get<double>("ShadowSoftness")!;
        set => Set("ShadowSoftness", value);
    }
    public bool ShadowStable
    {
        get => Get<bool>("ShadowStable")!;
        set => Set("ShadowStable", value);
    }
    public double ShadowStrength
    {
        get => Get<double>("ShadowStrength")!;
        set => Set("ShadowStrength", value);
    }
    public object? ShadowType
    {
        get => Get<object?>("ShadowType")!;
        set => Set("ShadowType", value);
    }
    public double ShadowVSMAnisotropy
    {
        get => Get<double>("ShadowVSMAnisotropy")!;
        set => Set("ShadowVSMAnisotropy", value);
    }
    public double ShadowVSMBleedReduction
    {
        get => Get<double>("ShadowVSMBleedReduction")!;
        set => Set("ShadowVSMBleedReduction", value);
    }
    public double ShadowVSMBlur
    {
        get => Get<double>("ShadowVSMBlur")!;
        set => Set("ShadowVSMBlur", value);
    }
    public bool ShadowVSMELVSM
    {
        get => Get<bool>("ShadowVSMELVSM")!;
        set => Set("ShadowVSMELVSM", value);
    }
    public bool ShadowVSMHighPrecision
    {
        get => Get<bool>("ShadowVSMHighPrecision")!;
        set => Set("ShadowVSMHighPrecision", value);
    }
    public double ShadowVSMMSAASamples
    {
        get => Get<double>("ShadowVSMMSAASamples")!;
        set => Set("ShadowVSMMSAASamples", value);
    }
    public bool ShadowVSMMipmapping
    {
        get => Get<bool>("ShadowVSMMipmapping")!;
        set => Set("ShadowVSMMipmapping", value);
    }
    public double SunAngularRadius
    {
        get => Get<double>("SunAngularRadius")!;
        set => Set("SunAngularRadius", value);
    }
    public Color3 SunColor
    {
        get => Get<Color3>("SunColor")!;
        set => Set("SunColor", value);
    }
    public double SunHaloFalloff
    {
        get => Get<double>("SunHaloFalloff")!;
        set => Set("SunHaloFalloff", value);
    }
    public double SunHaloSize
    {
        get => Get<double>("SunHaloSize")!;
        set => Set("SunHaloSize", value);
    }
    public Enum.Technology Technology
    {
        get => Get<Enum.Technology>("Technology")!;
        set => Set("Technology", value);
    }
    public string TimeOfDay
    {
        get => Get<string>("TimeOfDay")!;
        set => Set("TimeOfDay", value);
    }
    public object? GetMinutesAfterMidnight() => Call<object?>("GetMinutesAfterMidnight", [])!;
    public object? GetSunDirection() => Call<object?>("GetSunDirection", [])!;
    public object? SetMinutesAfterMidnight(double minutes) => Call<object?>("SetMinutesAfterMidnight", [minutes])!;
}

public partial class LineForce2D : Constraint2D
{
    protected internal LineForce2D(Handle handle) : base(handle) { }
    public LineForce2D() : base(Create("LineForce2D")) { }
    public LineForce2D(Instance? parent) : base(Create("LineForce2D")) => Parent = parent!;
}

public partial class LineHandleAdornment : ValueBase
{
    protected internal LineHandleAdornment(Handle handle) : base(handle) { }
    public LineHandleAdornment() : base(Create("LineHandleAdornment")) { }
    public LineHandleAdornment(Instance? parent) : base(Create("LineHandleAdornment")) => Parent = parent!;
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public double Length
    {
        get => Get<double>("Length")!;
        set => Set("Length", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
}

public partial class LinearVelocity : Constraint
{
    protected internal LinearVelocity(Handle handle) : base(handle) { }
    public LinearVelocity() : base(Create("LinearVelocity")) { }
    public LinearVelocity(Instance? parent) : base(Create("LinearVelocity")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public object? ForceLimitMode
    {
        get => Get<object?>("ForceLimitMode")!;
        set => Set("ForceLimitMode", value);
    }
    public bool ForceLimitsEnabled
    {
        get => Get<bool>("ForceLimitsEnabled")!;
        set => Set("ForceLimitsEnabled", value);
    }
    public Vector3 LineDirection
    {
        get => Get<Vector3>("LineDirection")!;
        set => Set("LineDirection", value);
    }
    public double LineVelocity
    {
        get => Get<double>("LineVelocity")!;
        set => Set("LineVelocity", value);
    }
    public Vector3 MaxAxesForce
    {
        get => Get<Vector3>("MaxAxesForce")!;
        set => Set("MaxAxesForce", value);
    }
    public double MaxForce
    {
        get => Get<double>("MaxForce")!;
        set => Set("MaxForce", value);
    }
    public Vector2 MaxPlanarAxesForce
    {
        get => Get<Vector2>("MaxPlanarAxesForce")!;
        set => Set("MaxPlanarAxesForce", value);
    }
    public Vector2 PlaneVelocity
    {
        get => Get<Vector2>("PlaneVelocity")!;
        set => Set("PlaneVelocity", value);
    }
    public Vector3 PrimaryTangentAxis
    {
        get => Get<Vector3>("PrimaryTangentAxis")!;
        set => Set("PrimaryTangentAxis", value);
    }
    public bool ReactionForceEnabled
    {
        get => Get<bool>("ReactionForceEnabled")!;
        set => Set("ReactionForceEnabled", value);
    }
    public object? RelativeTo
    {
        get => Get<object?>("RelativeTo")!;
        set => Set("RelativeTo", value);
    }
    public Vector3 SecondaryTangentAxis
    {
        get => Get<Vector3>("SecondaryTangentAxis")!;
        set => Set("SecondaryTangentAxis", value);
    }
    public Vector3 VectorVelocity
    {
        get => Get<Vector3>("VectorVelocity")!;
        set => Set("VectorVelocity", value);
    }
    public object? VelocityConstraintMode
    {
        get => Get<object?>("VelocityConstraintMode")!;
        set => Set("VelocityConstraintMode", value);
    }
}

public partial class LinearVelocity2D : Constraint2D
{
    protected internal LinearVelocity2D(Handle handle) : base(handle) { }
    public LinearVelocity2D() : base(Create("LinearVelocity2D")) { }
    public LinearVelocity2D(Instance? parent) : base(Create("LinearVelocity2D")) => Parent = parent!;
}

public partial class LocalScript : BaseScript
{
    protected internal LocalScript(Handle handle) : base(handle) { }
    public LocalScript() : base(Create("LocalScript")) { }
    public LocalScript(Instance? parent) : base(Create("LocalScript")) => Parent = parent!;
    public bool Disabled
    {
        get => Get<bool>("Disabled")!;
        set => Set("Disabled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string Language
    {
        get => Get<string>("Language")!;
        set => Set("Language", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
}

public partial class LocalizationService : Service
{
    protected internal LocalizationService(Handle handle) : base(handle) { }
    public string RobloxLocaleId
    {
        get => Get<string>("RobloxLocaleId")!;
        set => Set("RobloxLocaleId", value);
    }
    public string StudioLocaleId
    {
        get => Get<string>("StudioLocaleId")!;
        set => Set("StudioLocaleId", value);
    }
    public string SystemLocaleId
    {
        get => Get<string>("SystemLocaleId")!;
        set => Set("SystemLocaleId", value);
    }
    public object? GetAvailableLocales() => Call<object?>("GetAvailableLocales", [])!;
    public object? LoadTranslationFile(string path, string arg2) => Call<object?>("LoadTranslationFile", [path, arg2])!;
    public object? LoadTranslations(string arg1, string arg2) => Call<object?>("LoadTranslations", [arg1, arg2])!;
    public object? SetLocale(string locale, string? replacement = null) => Call<object?>("SetLocale", [locale, replacement])!;
    public object? SetStudioLocale(string locale) => Call<object?>("SetStudioLocale", [locale])!;
    public object? Translate(string arg1) => Call<object?>("Translate", [arg1])!;
    public object? TranslateStudio(string arg1) => Call<object?>("TranslateStudio", [arg1])!;
}

public partial class LocalizationTable : Instance
{
    protected internal LocalizationTable(Handle handle) : base(handle) { }
    public LocalizationTable() : base(Create("LocalizationTable")) { }
    public LocalizationTable(Instance? parent) : base(Create("LocalizationTable")) => Parent = parent!;
    public string SerializedEntries
    {
        get => Get<string>("SerializedEntries")!;
        set => Set("SerializedEntries", value);
    }
    public string SourceLocaleId
    {
        get => Get<string>("SourceLocaleId")!;
        set => Set("SourceLocaleId", value);
    }
    public object? GetEntries() => Call<object?>("GetEntries", [])!;
    public object? RemoveEntry(string path, string arg2, string arg3, string new_value, string text) => Call<object?>("RemoveEntry", [path, arg2, arg3, new_value, text])!;
    public object? RemoveEntryValue(string path, string arg2, string arg3, string new_value, string text) => Call<object?>("RemoveEntryValue", [path, arg2, arg3, new_value, text])!;
    public object? RemoveTargetLocale(string raw) => Call<object?>("RemoveTargetLocale", [raw])!;
    public object? SetEntries() => Call<object?>("SetEntries", [])!;
    public object? SetEntryContext() => Call<object?>("SetEntryContext", [])!;
    public object? SetEntryExample() => Call<object?>("SetEntryExample", [])!;
    public object? SetEntryKey() => Call<object?>("SetEntryKey", [])!;
    public object? SetEntrySource() => Call<object?>("SetEntrySource", [])!;
    public object? SetEntryValue() => Call<object?>("SetEntryValue", [])!;
}

public partial class LogService : Service
{
    protected internal LogService(Handle handle) : base(handle) { }
    public double ErrorCount
    {
        get => Get<double>("ErrorCount")!;
        set => Set("ErrorCount", value);
    }
    public double HistoryGeneration
    {
        get => Get<double>("HistoryGeneration")!;
        set => Set("HistoryGeneration", value);
    }
    public double InfoCount
    {
        get => Get<double>("InfoCount")!;
        set => Set("InfoCount", value);
    }
    public double MessageCount
    {
        get => Get<double>("MessageCount")!;
        set => Set("MessageCount", value);
    }
    public double WarningCount
    {
        get => Get<double>("WarningCount")!;
        set => Set("WarningCount", value);
    }
    public Signal MessageOut
    {
        get => Get<Signal>("MessageOut")!;
    }
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? ClearOutput() => Call<object?>("ClearOutput", [])!;
    public object? Error() => Call<object?>("Error", [])!;
    public object? GetLogHistory() => Call<object?>("GetLogHistory", [])!;
    public object? Info() => Call<object?>("Info", [])!;
    public object? Log(string message) => Call<object?>("Log", [message])!;
    public object? Warn() => Call<object?>("Warn", [])!;
}

public partial class LuauService : Service
{
    protected internal LuauService(Handle handle) : base(handle) { }
    public object? BeginTypeCheck(string source) => Call<object?>("BeginTypeCheck", [source])!;
    public object? Diagnose(string source) => Call<object?>("Diagnose", [source])!;
    public object? GetApiDefinitions() => Call<object?>("GetApiDefinitions", [])!;
    public object? GetExportedTypes(string source) => Call<object?>("GetExportedTypes", [source])!;
    public object? GetLintRules() => Call<object?>("GetLintRules", [])!;
    public object? PollTypeCheck(double arg1) => Call<object?>("PollTypeCheck", [arg1])!;
    public object? Tokenize(string source) => Call<object?>("Tokenize", [source])!;
    public object? TypeCheck(string source) => Call<object?>("TypeCheck", [source])!;
}

public partial class MarketplaceService : Service
{
    protected internal MarketplaceService(Handle handle) : base(handle) { }
    public string AssetInfoName
    {
        get => Get<string>("AssetInfoName")!;
        set => Set("AssetInfoName", value);
    }
    public string ProductInfoName
    {
        get => Get<string>("ProductInfoName")!;
        set => Set("ProductInfoName", value);
    }
    public object? GetAssetInfo() => Call<object?>("GetAssetInfo", [])!;
    public object? GetProductInfo() => Call<object?>("GetProductInfo", [])!;
    public object? PromptGamePassPurchase() => Call<object?>("PromptGamePassPurchase", [])!;
    public object? PromptProductPurchase() => Call<object?>("PromptProductPurchase", [])!;
    public object? PromptSubscriptionPurchase() => Call<object?>("PromptSubscriptionPurchase", [])!;
}

public partial class MaterialService : Service
{
    protected internal MaterialService(Handle handle) : base(handle) { }
}

public partial class MaterialVariant : Instance
{
    protected internal MaterialVariant(Handle handle) : base(handle) { }
    public MaterialVariant() : base(Create("MaterialVariant")) { }
    public MaterialVariant(Instance? parent) : base(Create("MaterialVariant")) => Parent = parent!;
    public object? AOStrength
    {
        get => Get<object?>("AOStrength")!;
        set => Set("AOStrength", value);
    }
    public Enum.AlphaMode AlphaMode
    {
        get => Get<Enum.AlphaMode>("AlphaMode")!;
        set => Set("AlphaMode", value);
    }
    public Enum.Material BaseMaterial
    {
        get => Get<Enum.Material>("BaseMaterial")!;
        set => Set("BaseMaterial", value);
    }
    public object? DisplacementSubdivisions
    {
        get => Get<object?>("DisplacementSubdivisions")!;
        set => Set("DisplacementSubdivisions", value);
    }
    public object? HeightMidlevel
    {
        get => Get<object?>("HeightMidlevel")!;
        set => Set("HeightMidlevel", value);
    }
    public object? HeightScale
    {
        get => Get<object?>("HeightScale")!;
        set => Set("HeightScale", value);
    }
    public Enum.MaterialPattern MaterialPattern
    {
        get => Get<Enum.MaterialPattern>("MaterialPattern")!;
        set => Set("MaterialPattern", value);
    }
    public object? ParallaxSteps
    {
        get => Get<object?>("ParallaxSteps")!;
        set => Set("ParallaxSteps", value);
    }
}

public partial class MatrixService : Service
{
    protected internal MatrixService(Handle handle) : base(handle) { }
    public string DefaultHomeserver
    {
        get => Get<string>("DefaultHomeserver")!;
        set => Set("DefaultHomeserver", value);
    }
    public string DeviceName
    {
        get => Get<string>("DeviceName")!;
        set => Set("DeviceName", value);
    }
    public bool RememberSession
    {
        get => Get<bool>("RememberSession")!;
        set => Set("RememberSession", value);
    }
    public object? Session
    {
        get => Get<object?>("Session")!;
        set => Set("Session", value);
    }
    public Signal SessionChanged
    {
        get => Get<Signal>("SessionChanged")!;
    }
    public object? AuthedRequest() => Call<object?>("AuthedRequest", [])!;
    public object? CheckUsername() => Call<object?>("CheckUsername", [])!;
    public object? CreateDirectRoom() => Call<object?>("CreateDirectRoom", [])!;
    public object? CreateRoom() => Call<object?>("CreateRoom", [])!;
    public object? DescribeError() => Call<object?>("DescribeError", [])!;
    public object? ForgetRoom() => Call<object?>("ForgetRoom", [])!;
    public object? GetJoinedRooms() => Call<object?>("GetJoinedRooms", [])!;
    public object? GetMembers() => Call<object?>("GetMembers", [])!;
    public object? GetMessages() => Call<object?>("GetMessages", [])!;
    public object? GetProfile() => Call<object?>("GetProfile", [])!;
    public object? GetRoomInfo() => Call<object?>("GetRoomInfo", [])!;
    public object? GetRoomState() => Call<object?>("GetRoomState", [])!;
    public object? GetRooms() => Call<object?>("GetRooms", [])!;
    public object? GetSession() => Call<object?>("GetSession", [])!;
    public object? InviteUser() => Call<object?>("InviteUser", [])!;
    public object? JoinRoom() => Call<object?>("JoinRoom", [])!;
    public object? LeaveRoom() => Call<object?>("LeaveRoom", [])!;
    public object? Login() => Call<object?>("Login", [])!;
    public object? Logout() => Call<object?>("Logout", [])!;
    public object? MarkRead() => Call<object?>("MarkRead", [])!;
    public object? MxcToHttp() => Call<object?>("MxcToHttp", [])!;
    public object? NewTxnId() => Call<object?>("NewTxnId", [])!;
    public object? NormalizeHomeserver(string arg1) => Call<object?>("NormalizeHomeserver", [arg1])!;
    public object? NormalizeUsername(string arg1) => Call<object?>("NormalizeUsername", [arg1])!;
    public object? OnSessionChanged() => Call<object?>("OnSessionChanged", [])!;
    public object? ParseEvent() => Call<object?>("ParseEvent", [])!;
    public object? Register() => Call<object?>("Register", [])!;
    public object? ResolveHomeserver(string arg1) => Call<object?>("ResolveHomeserver", [arg1])!;
    public object? SendMessage() => Call<object?>("SendMessage", [])!;
    public object? SetDisplayName() => Call<object?>("SetDisplayName", [])!;
    public object? SetRememberSession(bool enabled) => Call<object?>("SetRememberSession", [enabled])!;
    public object? SetSession() => Call<object?>("SetSession", [])!;
    public object? SetTyping() => Call<object?>("SetTyping", [])!;
    public object? StartSync() => Call<object?>("StartSync", [])!;
    public object? SummarizeSync(object? arg1 = null, string? arg2 = null) => Call<object?>("SummarizeSync", [arg1, arg2])!;
    public object? Sync() => Call<object?>("Sync", [])!;
    public object? Whoami() => Call<object?>("Whoami", [])!;
}

public partial class MemoryStoreService : Service
{
    protected internal MemoryStoreService(Handle handle) : base(handle) { }
    public object? CreateHashMap() => Call<object?>("CreateHashMap", [])!;
    public object? CreateMemoryQueue() => Call<object?>("CreateMemoryQueue", [])!;
    public object? CreateMemoryStore() => Call<object?>("CreateMemoryStore", [])!;
    public object? CreateQueue() => Call<object?>("CreateQueue", [])!;
    public object? CreateSortedMap() => Call<object?>("CreateSortedMap", [])!;
    public object? GetHashMap() => Call<object?>("GetHashMap", [])!;
    public object? GetMap() => Call<object?>("GetMap", [])!;
    public object? GetQueue() => Call<object?>("GetQueue", [])!;
    public object? GetSortedMap() => Call<object?>("GetSortedMap", [])!;
}

public partial class MessagingService : Service
{
    protected internal MessagingService(Handle handle) : base(handle) { }
    public double[] GetSubscribers(string topic) => Call<double[]>("GetSubscribers", [topic])!;
    public string[] GetTopics() => Call<string[]>("GetTopics", [])!;
    public void Publish(string topic, object? payload = null) => Call("Publish", [topic, payload]);
    public Task PublishAsync(string topic, object? payload = null) => CallAsync("PublishAsync", [topic, payload]);
    public object? Subscribe(string topic, Delegate callback) => Call<object?>("Subscribe", [topic, callback])!;
    public Task<Connection> SubscribeAsync(string topic, Delegate callback) => CallAsync<Connection>("SubscribeAsync", [topic, callback]);
    public void Unsubscribe(string topic, Connection? connection = null) => Call("Unsubscribe", [topic, connection]);
    public void UnsubscribeAll(string? topic = null) => Call("UnsubscribeAll", [topic]);
}

public partial class Mirror : Instance
{
    protected internal Mirror(Handle handle) : base(handle) { }
    public Mirror() : base(Create("Mirror")) { }
    public Mirror(Instance? parent) : base(Create("Mirror")) => Parent = parent!;
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Face
    {
        get => Get<object?>("Face")!;
        set => Set("Face", value);
    }
    public double MaxDistance
    {
        get => Get<double>("MaxDistance")!;
        set => Set("MaxDistance", value);
    }
    public double Reflectivity
    {
        get => Get<double>("Reflectivity")!;
        set => Set("Reflectivity", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public bool Shadows
    {
        get => Get<bool>("Shadows")!;
        set => Set("Shadows", value);
    }
}

public partial class ModService : Service
{
    protected internal ModService(Handle handle) : base(handle) { }
    public string ModsFolder
    {
        get => Get<string>("ModsFolder")!;
        set => Set("ModsFolder", value);
    }
    public Signal ModLoaded
    {
        get => Get<Signal>("ModLoaded")!;
    }
    public object? GetAvailableMods() => Call<object?>("GetAvailableMods", [])!;
    public object? GetLoadedMods() => Call<object?>("GetLoadedMods", [])!;
    public object? LoadMod(string id) => Call<object?>("LoadMod", [id])!;
    public object? LoadModFromBuffer(string id, byte[] arg2) => Call<object?>("LoadModFromBuffer", [id, arg2])!;
    public object? SetReplicatedModHandler() => Call<object?>("SetReplicatedModHandler", [])!;
    public object? UnloadMod(string arg1) => Call<object?>("UnloadMod", [arg1])!;
}

public partial class Model2D : Instance
{
    protected internal Model2D(Handle handle) : base(handle) { }
    public Model2D() : base(Create("Model2D")) { }
    public Model2D(Instance? parent) : base(Create("Model2D")) => Parent = parent!;
    public object? PrimaryPart
    {
        get => Get<object?>("PrimaryPart")!;
        set => Set("PrimaryPart", value);
    }
    public object? GetBoundingBox() => Call<object?>("GetBoundingBox", [])!;
    public object? GetExtentsSize() => Call<object?>("GetExtentsSize", [])!;
    public object? GetPivot() => Call<object?>("GetPivot", [])!;
    public object? PivotTo() => Call<object?>("PivotTo", [])!;
}

public partial class ModuleScript : Instance
{
    protected internal ModuleScript(Handle handle) : base(handle) { }
    public ModuleScript() : base(Create("ModuleScript")) { }
    public ModuleScript(Instance? parent) : base(Create("ModuleScript")) => Parent = parent!;
    public string Language
    {
        get => Get<string>("Language")!;
        set => Set("Language", value);
    }
    public string LinkedSource
    {
        get => Get<string>("LinkedSource")!;
        set => Set("LinkedSource", value);
    }
    public string ScriptGuid
    {
        get => Get<string>("ScriptGuid")!;
        set => Set("ScriptGuid", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
}

public partial class MotionBlurEffect : LightingEffect
{
    protected internal MotionBlurEffect(Handle handle) : base(handle) { }
    public MotionBlurEffect() : base(Create("MotionBlurEffect")) { }
    public MotionBlurEffect(Instance? parent) : base(Create("MotionBlurEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class Motor6D : JointInstance
{
    protected internal Motor6D(Handle handle) : base(handle) { }
    public Motor6D() : base(Create("Motor6D")) { }
    public Motor6D(Instance? parent) : base(Create("Motor6D")) => Parent = parent!;
    public double CurrentAngle
    {
        get => Get<double>("CurrentAngle")!;
        set => Set("CurrentAngle", value);
    }
    public double DesiredAngle
    {
        get => Get<double>("DesiredAngle")!;
        set => Set("DesiredAngle", value);
    }
    public double MaxVelocity
    {
        get => Get<double>("MaxVelocity")!;
        set => Set("MaxVelocity", value);
    }
    public CFrame Transform
    {
        get => Get<CFrame>("Transform")!;
        set => Set("Transform", value);
    }
    public object? SetDesiredAngle(params object?[] arguments) => Call<object?>("SetDesiredAngle", arguments)!;
}

public partial class Mouse : Instance
{
    protected internal Mouse(Handle handle) : base(handle) { }
    public CFrame Hit
    {
        get => Get<CFrame>("Hit")!;
        set => Set("Hit", value);
    }
    public string Icon
    {
        get => Get<string>("Icon")!;
        set => Set("Icon", value);
    }
    public object? IconContent
    {
        get => Get<object?>("IconContent")!;
        set => Set("IconContent", value);
    }
    public CFrame Origin
    {
        get => Get<CFrame>("Origin")!;
        set => Set("Origin", value);
    }
    public object? Target
    {
        get => Get<object?>("Target")!;
        set => Set("Target", value);
    }
    public object? TargetFilter
    {
        get => Get<object?>("TargetFilter")!;
        set => Set("TargetFilter", value);
    }
    public object? TargetSurface
    {
        get => Get<object?>("TargetSurface")!;
        set => Set("TargetSurface", value);
    }
    public Ray UnitRay
    {
        get => Get<Ray>("UnitRay")!;
        set => Set("UnitRay", value);
    }
    public double ViewSizeX
    {
        get => Get<double>("ViewSizeX")!;
        set => Set("ViewSizeX", value);
    }
    public double ViewSizeY
    {
        get => Get<double>("ViewSizeY")!;
        set => Set("ViewSizeY", value);
    }
    public double X
    {
        get => Get<double>("X")!;
        set => Set("X", value);
    }
    public double Y
    {
        get => Get<double>("Y")!;
        set => Set("Y", value);
    }
    public Signal Button1Down
    {
        get => Get<Signal>("Button1Down")!;
    }
    public Signal Button1Up
    {
        get => Get<Signal>("Button1Up")!;
    }
    public Signal Button2Down
    {
        get => Get<Signal>("Button2Down")!;
    }
    public Signal Button2Up
    {
        get => Get<Signal>("Button2Up")!;
    }
    public Signal Idle
    {
        get => Get<Signal>("Idle")!;
    }
    public Signal KeyDown
    {
        get => Get<Signal>("KeyDown")!;
    }
    public Signal KeyUp
    {
        get => Get<Signal>("KeyUp")!;
    }
    public Signal Move
    {
        get => Get<Signal>("Move")!;
    }
    public Signal WheelBackward
    {
        get => Get<Signal>("WheelBackward")!;
    }
    public Signal WheelForward
    {
        get => Get<Signal>("WheelForward")!;
    }
}

public partial class MovementController : Instance
{
    protected internal MovementController(Handle handle) : base(handle) { }
    public MovementController() : base(Create("MovementController")) { }
    public MovementController(Instance? parent) : base(Create("MovementController")) => Parent = parent!;
    public double Acceleration
    {
        get => Get<double>("Acceleration")!;
        set => Set("Acceleration", value);
    }
    public double AirControl
    {
        get => Get<double>("AirControl")!;
        set => Set("AirControl", value);
    }
    public bool AnalogInput
    {
        get => Get<bool>("AnalogInput")!;
        set => Set("AnalogInput", value);
    }
    public double DecelerationMultiplier
    {
        get => Get<double>("DecelerationMultiplier")!;
        set => Set("DecelerationMultiplier", value);
    }
    public double JumpBufferTime
    {
        get => Get<double>("JumpBufferTime")!;
        set => Set("JumpBufferTime", value);
    }
    public double SpeedMultiplier
    {
        get => Get<double>("SpeedMultiplier")!;
        set => Set("SpeedMultiplier", value);
    }
    public bool UseAutomaticAcceleration
    {
        get => Get<bool>("UseAutomaticAcceleration")!;
        set => Set("UseAutomaticAcceleration", value);
    }
}

public partial class NativePluginLoader : Service
{
    protected internal NativePluginLoader(Handle handle) : base(handle) { }
    public object? ApproveProjectPlugin(string plugin_id, string arg2) => Call<object?>("ApproveProjectPlugin", [plugin_id, arg2])!;
    public object? GetExtensionDirectory() => Call<object?>("GetExtensionDirectory", [])!;
    public object? GetLoadedPlugins() => Call<object?>("GetLoadedPlugins", [])!;
    public object? GetNativePlugins() => Call<object?>("GetNativePlugins", [])!;
    public object? GetPluginSetting(string plugin_id, string setting_key) => Call<object?>("GetPluginSetting", [plugin_id, setting_key])!;
    public object? GetProjectStatus() => Call<object?>("GetProjectStatus", [])!;
    public object? Load(string arg1) => Call<object?>("Load", [arg1])!;
    public object? LoadNativePlugin(string arg1) => Call<object?>("LoadNativePlugin", [arg1])!;
    public object? RetryProjectPlugin(string plugin_id, string arg2) => Call<object?>("RetryProjectPlugin", [plugin_id, arg2])!;
    public object? ReviewPlugin(string arg1) => Call<object?>("ReviewPlugin", [arg1])!;
    public object? SetPluginSetting(string plugin_id, string setting_key) => Call<object?>("SetPluginSetting", [plugin_id, setting_key])!;
    public object? SetProjectPluginEnabled(string plugin_id, bool arg2, string? arg3 = null) => Call<object?>("SetProjectPluginEnabled", [plugin_id, arg2, arg3])!;
    public object? UninstallPlugin(string arg1) => Call<object?>("UninstallPlugin", [arg1])!;
    public object? Unload(string name) => Call<object?>("Unload", [name])!;
    public object? UnloadAll() => Call<object?>("UnloadAll", [])!;
    public object? UnloadNativePlugin(string name) => Call<object?>("UnloadNativePlugin", [name])!;
}

public partial class NavigationPath2D : Instance
{
    protected internal NavigationPath2D(Handle handle) : base(handle) { }
    public object? Status
    {
        get => Get<object?>("Status")!;
        set => Set("Status", value);
    }
    public Signal Blocked
    {
        get => Get<Signal>("Blocked")!;
    }
    public Signal Unblocked
    {
        get => Get<Signal>("Unblocked")!;
    }
    public Task<object?> CheckOcclusionAsync(double start_index) => CallAsync<object?>("CheckOcclusionAsync", [start_index]);
    public Task<object?> ComputeAsync(Vector2 start, Vector2 finish) => CallAsync<object?>("ComputeAsync", [start, finish]);
    public object? GetPointCoordinates() => Call<object?>("GetPointCoordinates", [])!;
    public object? GetWaypoints() => Call<object?>("GetWaypoints", [])!;
}

public partial class NegateOperation : PartOperation
{
    protected internal NegateOperation(Handle handle) : base(handle) { }
}

public partial class NetworkEmulator : Instance
{
    protected internal NetworkEmulator(Handle handle) : base(handle) { }
    public double Jitter
    {
        get => Get<double>("Jitter")!;
        set => Set("Jitter", value);
    }
    public double Latency
    {
        get => Get<double>("Latency")!;
        set => Set("Latency", value);
    }
    public double Loss
    {
        get => Get<double>("Loss")!;
        set => Set("Loss", value);
    }
    public double Reorder
    {
        get => Get<double>("Reorder")!;
        set => Set("Reorder", value);
    }
    public object? Drain(double? now = null) => Call<object?>("Drain", [now])!;
    public object? Send(object? arg1 = null, bool? reliable = null, double? now = null) => Call<object?>("Send", [arg1, reliable, now])!;
}

public partial class NightSkyEffect : LightingEffect
{
    protected internal NightSkyEffect(Handle handle) : base(handle) { }
    public NightSkyEffect() : base(Create("NightSkyEffect")) { }
    public NightSkyEffect(Instance? parent) : base(Create("NightSkyEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class NoCollisionConstraint : Instance
{
    protected internal NoCollisionConstraint(Handle handle) : base(handle) { }
    public NoCollisionConstraint() : base(Create("NoCollisionConstraint")) { }
    public NoCollisionConstraint(Instance? parent) : base(Create("NoCollisionConstraint")) => Parent = parent!;
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Part0
    {
        get => Get<object?>("Part0")!;
        set => Set("Part0", value);
    }
    public object? Part1
    {
        get => Get<object?>("Part1")!;
        set => Set("Part1", value);
    }
}

public partial class NumberRangeValue : ValueBase
{
    protected internal NumberRangeValue(Handle handle) : base(handle) { }
    public NumberRangeValue() : base(Create("NumberRangeValue")) { }
    public NumberRangeValue(Instance? parent) : base(Create("NumberRangeValue")) => Parent = parent!;
    public NumberRange Value
    {
        get => Get<NumberRange>("Value")!;
        set => Set("Value", value);
    }
}

public partial class NumberSequenceValue : ValueBase
{
    protected internal NumberSequenceValue(Handle handle) : base(handle) { }
    public NumberSequenceValue() : base(Create("NumberSequenceValue")) { }
    public NumberSequenceValue(Instance? parent) : base(Create("NumberSequenceValue")) => Parent = parent!;
    public NumberSequence Value
    {
        get => Get<NumberSequence>("Value")!;
        set => Set("Value", value);
    }
}

public partial class NumberValue : ValueBase
{
    protected internal NumberValue(Handle handle) : base(handle) { }
    public NumberValue() : base(Create("NumberValue")) { }
    public NumberValue(Instance? parent) : base(Create("NumberValue")) => Parent = parent!;
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
}

public partial class ObjectValue : ValueBase
{
    protected internal ObjectValue(Handle handle) : base(handle) { }
    public ObjectValue() : base(Create("ObjectValue")) { }
    public ObjectValue(Instance? parent) : base(Create("ObjectValue")) => Parent = parent!;
    public double New
    {
        get => Get<double>("New")!;
        set => Set("New", value);
    }
    public object? Value
    {
        get => Get<object?>("Value")!;
        set => Set("Value", value);
    }
}

public partial class Packages : Service
{
    protected internal Packages(Handle handle) : base(handle) { }
    public string DownloadedPackagesPath
    {
        get => Get<string>("DownloadedPackagesPath")!;
        set => Set("DownloadedPackagesPath", value);
    }
    public string MarketplaceServer
    {
        get => Get<string>("MarketplaceServer")!;
        set => Set("MarketplaceServer", value);
    }
    public object? AcquirePackage(string arg1, string arg2) => Call<object?>("AcquirePackage", [arg1, arg2])!;
    public object? BrowseMarketplace() => Call<object?>("BrowseMarketplace", [])!;
    public object? CreateLocalPlugin(object? arg1, string arg2) => Call<object?>("CreateLocalPlugin", [arg1, arg2])!;
    public object? DeletePlugin(string arg1, string arg2) => Call<object?>("DeletePlugin", [arg1, arg2])!;
    public object? DownloadPackage() => Call<object?>("DownloadPackage", [])!;
    public Task<object?> DownloadPackageAsync() => CallAsync<object?>("DownloadPackageAsync", []);
    public object? GetDownloadedPackages() => Call<object?>("GetDownloadedPackages", [])!;
    public object? GetMarketplacePackage(string arg1, string arg2) => Call<object?>("GetMarketplacePackage", [arg1, arg2])!;
    public object? GetPackage(object? arg1, string arg2, string arg3) => Call<object?>("GetPackage", [arg1, arg2, arg3])!;
    public object? GetPackageVersion(object? arg1, string arg2, string arg3, string arg4) => Call<object?>("GetPackageVersion", [arg1, arg2, arg3, arg4])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? ListAcquisitions() => Call<object?>("ListAcquisitions", [])!;
    public object? ListDownloadedPackages() => Call<object?>("ListDownloadedPackages", [])!;
    public object? ListReviews(string arg1, string arg2) => Call<object?>("ListReviews", [arg1, arg2])!;
    public object? PublishInstance(params object?[] arguments) => Call<object?>("PublishInstance", arguments)!;
    public object? PublishPackage(object? arg1, object? arg2, string arg3) => Call<object?>("PublishPackage", [arg1, arg2, arg3])!;
    public object? ResolvePackages() => Call<object?>("ResolvePackages", [])!;
    public object? SearchPackages() => Call<object?>("SearchPackages", [])!;
    public object? SetPluginEnabled(string arg1, string arg2, string arg3, bool enabled) => Call<object?>("SetPluginEnabled", [arg1, arg2, arg3, enabled])!;
    public object? SubmitReview(string arg1, string arg2) => Call<object?>("SubmitReview", [arg1, arg2])!;
    public object? UpdatePackage(object? arg1, string arg2, string arg3) => Call<object?>("UpdatePackage", [arg1, arg2, arg3])!;
    public object? YankPackageVersion(object? arg1, string arg2, string arg3, string arg4) => Call<object?>("YankPackageVersion", [arg1, arg2, arg3, arg4])!;
}

public partial class ParticleEmitter : Instance
{
    protected internal ParticleEmitter(Handle handle) : base(handle) { }
    public ParticleEmitter() : base(Create("ParticleEmitter")) { }
    public ParticleEmitter(Instance? parent) : base(Create("ParticleEmitter")) => Parent = parent!;
    public Vector3 Acceleration
    {
        get => Get<Vector3>("Acceleration")!;
        set => Set("Acceleration", value);
    }
    public NumberSequence AlphaErosion
    {
        get => Get<NumberSequence>("AlphaErosion")!;
        set => Set("AlphaErosion", value);
    }
    public NumberSequence BaseWarpStrength
    {
        get => Get<NumberSequence>("BaseWarpStrength")!;
        set => Set("BaseWarpStrength", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public double Buoyancy
    {
        get => Get<double>("Buoyancy")!;
        set => Set("Buoyancy", value);
    }
    public bool CollisionEnabled
    {
        get => Get<bool>("CollisionEnabled")!;
        set => Set("CollisionEnabled", value);
    }
    public double CollisionFriction
    {
        get => Get<double>("CollisionFriction")!;
        set => Set("CollisionFriction", value);
    }
    public double CollisionRadius
    {
        get => Get<double>("CollisionRadius")!;
        set => Set("CollisionRadius", value);
    }
    public double CollisionRestitution
    {
        get => Get<double>("CollisionRestitution")!;
        set => Set("CollisionRestitution", value);
    }
    public ColorSequence Color
    {
        get => Get<ColorSequence>("Color")!;
        set => Set("Color", value);
    }
    public object? DetailContent
    {
        get => Get<object?>("DetailContent")!;
        set => Set("DetailContent", value);
    }
    public bool DetailEnabled
    {
        get => Get<bool>("DetailEnabled")!;
        set => Set("DetailEnabled", value);
    }
    public NumberRange DetailRotSpeed
    {
        get => Get<NumberRange>("DetailRotSpeed")!;
        set => Set("DetailRotSpeed", value);
    }
    public NumberRange DetailRotation
    {
        get => Get<NumberRange>("DetailRotation")!;
        set => Set("DetailRotation", value);
    }
    public NumberSequence DetailScrollSpeedX
    {
        get => Get<NumberSequence>("DetailScrollSpeedX")!;
        set => Set("DetailScrollSpeedX", value);
    }
    public NumberSequence DetailScrollSpeedY
    {
        get => Get<NumberSequence>("DetailScrollSpeedY")!;
        set => Set("DetailScrollSpeedY", value);
    }
    public NumberSequence DetailSize
    {
        get => Get<NumberSequence>("DetailSize")!;
        set => Set("DetailSize", value);
    }
    public NumberSequence DetailSquash
    {
        get => Get<NumberSequence>("DetailSquash")!;
        set => Set("DetailSquash", value);
    }
    public NumberSequence DetailWarpStrength
    {
        get => Get<NumberSequence>("DetailWarpStrength")!;
        set => Set("DetailWarpStrength", value);
    }
    public double Distortion
    {
        get => Get<double>("Distortion")!;
        set => Set("Distortion", value);
    }
    public double Drag
    {
        get => Get<double>("Drag")!;
        set => Set("Drag", value);
    }
    public object? EmissionDirection
    {
        get => Get<object?>("EmissionDirection")!;
        set => Set("EmissionDirection", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public NumberRange FlipbookFramerate
    {
        get => Get<NumberRange>("FlipbookFramerate")!;
        set => Set("FlipbookFramerate", value);
    }
    public object? FlipbookLayout
    {
        get => Get<object?>("FlipbookLayout")!;
        set => Set("FlipbookLayout", value);
    }
    public object? FlipbookMode
    {
        get => Get<object?>("FlipbookMode")!;
        set => Set("FlipbookMode", value);
    }
    public double FlowInfluence
    {
        get => Get<double>("FlowInfluence")!;
        set => Set("FlowInfluence", value);
    }
    public Vector3 FlowVelocity
    {
        get => Get<Vector3>("FlowVelocity")!;
        set => Set("FlowVelocity", value);
    }
    public double FluidCohesion
    {
        get => Get<double>("FluidCohesion")!;
        set => Set("FluidCohesion", value);
    }
    public bool FluidEnabled
    {
        get => Get<bool>("FluidEnabled")!;
        set => Set("FluidEnabled", value);
    }
    public double FluidPressure
    {
        get => Get<double>("FluidPressure")!;
        set => Set("FluidPressure", value);
    }
    public double FluidRadius
    {
        get => Get<double>("FluidRadius")!;
        set => Set("FluidRadius", value);
    }
    public double FluidViscosity
    {
        get => Get<double>("FluidViscosity")!;
        set => Set("FluidViscosity", value);
    }
    public double GravityScale
    {
        get => Get<double>("GravityScale")!;
        set => Set("GravityScale", value);
    }
    public bool Is3D
    {
        get => Get<bool>("Is3D")!;
        set => Set("Is3D", value);
    }
    public NumberRange Lifetime
    {
        get => Get<NumberRange>("Lifetime")!;
        set => Set("Lifetime", value);
    }
    public double LightEmission
    {
        get => Get<double>("LightEmission")!;
        set => Set("LightEmission", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public object? Orientation
    {
        get => Get<object?>("Orientation")!;
        set => Set("Orientation", value);
    }
    public double Rate
    {
        get => Get<double>("Rate")!;
        set => Set("Rate", value);
    }
    public NumberRange RotSpeed
    {
        get => Get<NumberRange>("RotSpeed")!;
        set => Set("RotSpeed", value);
    }
    public NumberRange Rotation
    {
        get => Get<NumberRange>("Rotation")!;
        set => Set("Rotation", value);
    }
    public string Shader
    {
        get => Get<string>("Shader")!;
        set => Set("Shader", value);
    }
    public bool ShaderCompiled
    {
        get => Get<bool>("ShaderCompiled")!;
        set => Set("ShaderCompiled", value);
    }
    public string ShaderError
    {
        get => Get<string>("ShaderError")!;
        set => Set("ShaderError", value);
    }
    public object? Shape
    {
        get => Get<object?>("Shape")!;
        set => Set("Shape", value);
    }
    public object? ShapeInOut
    {
        get => Get<object?>("ShapeInOut")!;
        set => Set("ShapeInOut", value);
    }
    public object? ShapeStyle
    {
        get => Get<object?>("ShapeStyle")!;
        set => Set("ShapeStyle", value);
    }
    public NumberSequence Size
    {
        get => Get<NumberSequence>("Size")!;
        set => Set("Size", value);
    }
    public double Softness
    {
        get => Get<double>("Softness")!;
        set => Set("Softness", value);
    }
    public NumberRange Speed
    {
        get => Get<NumberRange>("Speed")!;
        set => Set("Speed", value);
    }
    public Vector2 SpreadAngle
    {
        get => Get<Vector2>("SpreadAngle")!;
        set => Set("SpreadAngle", value);
    }
    public NumberSequence Squash
    {
        get => Get<NumberSequence>("Squash")!;
        set => Set("Squash", value);
    }
    public string Texture
    {
        get => Get<string>("Texture")!;
        set => Set("Texture", value);
    }
    public NumberSequence Transparency
    {
        get => Get<NumberSequence>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double Turbulence
    {
        get => Get<double>("Turbulence")!;
        set => Set("Turbulence", value);
    }
    public double TurbulenceFrequency
    {
        get => Get<double>("TurbulenceFrequency")!;
        set => Set("TurbulenceFrequency", value);
    }
    public double VelocitySpread
    {
        get => Get<double>("VelocitySpread")!;
        set => Set("VelocitySpread", value);
    }
    public object? WarpContent
    {
        get => Get<object?>("WarpContent")!;
        set => Set("WarpContent", value);
    }
    public bool WarpEnabled
    {
        get => Get<bool>("WarpEnabled")!;
        set => Set("WarpEnabled", value);
    }
    public NumberRange WarpRotSpeed
    {
        get => Get<NumberRange>("WarpRotSpeed")!;
        set => Set("WarpRotSpeed", value);
    }
    public NumberRange WarpRotation
    {
        get => Get<NumberRange>("WarpRotation")!;
        set => Set("WarpRotation", value);
    }
    public NumberSequence WarpScrollSpeedX
    {
        get => Get<NumberSequence>("WarpScrollSpeedX")!;
        set => Set("WarpScrollSpeedX", value);
    }
    public NumberSequence WarpScrollSpeedY
    {
        get => Get<NumberSequence>("WarpScrollSpeedY")!;
        set => Set("WarpScrollSpeedY", value);
    }
    public NumberSequence WarpSize
    {
        get => Get<NumberSequence>("WarpSize")!;
        set => Set("WarpSize", value);
    }
    public NumberSequence WarpSquash
    {
        get => Get<NumberSequence>("WarpSquash")!;
        set => Set("WarpSquash", value);
    }
    public bool WindAffectsDrag
    {
        get => Get<bool>("WindAffectsDrag")!;
        set => Set("WindAffectsDrag", value);
    }
    public double ZOffset
    {
        get => Get<double>("ZOffset")!;
        set => Set("ZOffset", value);
    }
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? Emit() => Call<object?>("Emit", [])!;
    public object? GetUniform(params object?[] arguments) => Call<object?>("GetUniform", arguments)!;
    public object? GetUniforms(params object?[] arguments) => Call<object?>("GetUniforms", arguments)!;
    public object? RemoveUniform(params object?[] arguments) => Call<object?>("RemoveUniform", arguments)!;
    public object? SetUniform(params object?[] arguments) => Call<object?>("SetUniform", arguments)!;
}

public partial class ParticleEmitter2D : Instance
{
    protected internal ParticleEmitter2D(Handle handle) : base(handle) { }
    public ParticleEmitter2D() : base(Create("ParticleEmitter2D")) { }
    public ParticleEmitter2D(Instance? parent) : base(Create("ParticleEmitter2D")) => Parent = parent!;
    public Vector2 Acceleration
    {
        get => Get<Vector2>("Acceleration")!;
        set => Set("Acceleration", value);
    }
    public double Blend
    {
        get => Get<double>("Blend")!;
        set => Set("Blend", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public ColorSequence Color
    {
        get => Get<ColorSequence>("Color")!;
        set => Set("Color", value);
    }
    public double Drag
    {
        get => Get<double>("Drag")!;
        set => Set("Drag", value);
    }
    public double EmissionAngle
    {
        get => Get<double>("EmissionAngle")!;
        set => Set("EmissionAngle", value);
    }
    public object? EmissionMode
    {
        get => Get<object?>("EmissionMode")!;
        set => Set("EmissionMode", value);
    }
    public Vector2 EmissionOffset
    {
        get => Get<Vector2>("EmissionOffset")!;
        set => Set("EmissionOffset", value);
    }
    public Vector2 EmissionSpread
    {
        get => Get<Vector2>("EmissionSpread")!;
        set => Set("EmissionSpread", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FlipbookBlendFrames
    {
        get => Get<bool>("FlipbookBlendFrames")!;
        set => Set("FlipbookBlendFrames", value);
    }
    public NumberRange FlipbookFramerate
    {
        get => Get<NumberRange>("FlipbookFramerate")!;
        set => Set("FlipbookFramerate", value);
    }
    public object? FlipbookLayout
    {
        get => Get<object?>("FlipbookLayout")!;
        set => Set("FlipbookLayout", value);
    }
    public object? FlipbookMode
    {
        get => Get<object?>("FlipbookMode")!;
        set => Set("FlipbookMode", value);
    }
    public double FlipbookSizeX
    {
        get => Get<double>("FlipbookSizeX")!;
        set => Set("FlipbookSizeX", value);
    }
    public double FlipbookSizeY
    {
        get => Get<double>("FlipbookSizeY")!;
        set => Set("FlipbookSizeY", value);
    }
    public bool FlipbookStartRandom
    {
        get => Get<bool>("FlipbookStartRandom")!;
        set => Set("FlipbookStartRandom", value);
    }
    public NumberRange Lifetime
    {
        get => Get<NumberRange>("Lifetime")!;
        set => Set("Lifetime", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public bool LockedToParent
    {
        get => Get<bool>("LockedToParent")!;
        set => Set("LockedToParent", value);
    }
    public double Rate
    {
        get => Get<double>("Rate")!;
        set => Set("Rate", value);
    }
    public NumberRange RotSpeed
    {
        get => Get<NumberRange>("RotSpeed")!;
        set => Set("RotSpeed", value);
    }
    public NumberRange Rotation
    {
        get => Get<NumberRange>("Rotation")!;
        set => Set("Rotation", value);
    }
    public string Shader
    {
        get => Get<string>("Shader")!;
        set => Set("Shader", value);
    }
    public bool ShaderCompiled
    {
        get => Get<bool>("ShaderCompiled")!;
        set => Set("ShaderCompiled", value);
    }
    public string ShaderError
    {
        get => Get<string>("ShaderError")!;
        set => Set("ShaderError", value);
    }
    public NumberSequence Size
    {
        get => Get<NumberSequence>("Size")!;
        set => Set("Size", value);
    }
    public NumberRange Speed
    {
        get => Get<NumberRange>("Speed")!;
        set => Set("Speed", value);
    }
    public double SpreadAngle
    {
        get => Get<double>("SpreadAngle")!;
        set => Set("SpreadAngle", value);
    }
    public NumberSequence Squash
    {
        get => Get<NumberSequence>("Squash")!;
        set => Set("Squash", value);
    }
    public object? TextureContent
    {
        get => Get<object?>("TextureContent")!;
        set => Set("TextureContent", value);
    }
    public double TimeScale
    {
        get => Get<double>("TimeScale")!;
        set => Set("TimeScale", value);
    }
    public NumberSequence Transparency
    {
        get => Get<NumberSequence>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? Emit() => Call<object?>("Emit", [])!;
    public object? GetUniform(params object?[] arguments) => Call<object?>("GetUniform", arguments)!;
    public object? GetUniforms(params object?[] arguments) => Call<object?>("GetUniforms", arguments)!;
    public object? RemoveUniform(params object?[] arguments) => Call<object?>("RemoveUniform", arguments)!;
    public object? SetUniform(params object?[] arguments) => Call<object?>("SetUniform", arguments)!;
}

public partial class Path : Instance
{
    protected internal Path(Handle handle) : base(handle) { }
    public object? Status
    {
        get => Get<object?>("Status")!;
        set => Set("Status", value);
    }
    public Signal Blocked
    {
        get => Get<Signal>("Blocked")!;
    }
    public Signal Unblocked
    {
        get => Get<Signal>("Unblocked")!;
    }
    public Task<object?> CheckOcclusionAsync(double start_index) => CallAsync<object?>("CheckOcclusionAsync", [start_index]);
    public Task<object?> ComputeAsync(Vector3 start, Vector3 finish) => CallAsync<object?>("ComputeAsync", [start, finish]);
    public object? GetPointCoordinates() => Call<object?>("GetPointCoordinates", [])!;
    public object? GetWaypoints() => Call<object?>("GetWaypoints", [])!;
}

public partial class Path2D : GuiBase
{
    protected internal Path2D(Handle handle) : base(handle) { }
    public Path2D() : base(Create("Path2D")) { }
    public Path2D(Instance? parent) : base(Create("Path2D")) => Parent = parent!;
    public bool Closed
    {
        get => Get<bool>("Closed")!;
        set => Set("Closed", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public double SelectedControlPoint
    {
        get => Get<double>("SelectedControlPoint")!;
        set => Set("SelectedControlPoint", value);
    }
    public object? SelectedControlPointData
    {
        get => Get<object?>("SelectedControlPointData")!;
        set => Set("SelectedControlPointData", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
    public Signal ControlPointChanged
    {
        get => Get<Signal>("ControlPointChanged")!;
    }
    public object? GetBoundingRect() => Call<object?>("GetBoundingRect", [])!;
    public object? GetControlPoint() => Call<object?>("GetControlPoint", [])!;
    public object? GetControlPoints() => Call<object?>("GetControlPoints", [])!;
    public object? GetLength() => Call<object?>("GetLength", [])!;
    public object? GetMaxControlPoints() => Call<object?>("GetMaxControlPoints", [])!;
    public object? GetPositionOnCurve() => Call<object?>("GetPositionOnCurve", [])!;
    public object? GetPositionOnCurveArcLength() => Call<object?>("GetPositionOnCurveArcLength", [])!;
    public object? GetTangentOnCurve() => Call<object?>("GetTangentOnCurve", [])!;
    public object? GetTangentOnCurveArcLength() => Call<object?>("GetTangentOnCurveArcLength", [])!;
    public object? InsertControlPoint(object? arg1, Path2DControlPoint point) => Call<object?>("InsertControlPoint", [arg1, point])!;
    public object? RemoveControlPoint() => Call<object?>("RemoveControlPoint", [])!;
    public object? SetControlPoints() => Call<object?>("SetControlPoints", [])!;
    public object? UpdateControlPoint(object? arg1, Path2DControlPoint arg2) => Call<object?>("UpdateControlPoint", [arg1, arg2])!;
}

public partial class PathfindingService : Service
{
    protected internal PathfindingService(Handle handle) : base(handle) { }
    public double EmptyCutoff
    {
        get => Get<double>("EmptyCutoff")!;
        set => Set("EmptyCutoff", value);
    }
    public double MaxSlope
    {
        get => Get<double>("MaxSlope")!;
        set => Set("MaxSlope", value);
    }
    public Task<object?> ComputeRawPathAsync(Vector3 start, Vector3 finish, double? max_distance = null) => CallAsync<object?>("ComputeRawPathAsync", [start, finish, max_distance]);
    public Task<object?> ComputeSmoothPathAsync(Vector3 start, Vector3 finish, double? max_distance = null) => CallAsync<object?>("ComputeSmoothPathAsync", [start, finish, max_distance]);
    public object? CreatePath() => Call<object?>("CreatePath", [])!;
    public Task<object?> FindPathAsync(Vector3 start, Vector3 finish) => CallAsync<object?>("FindPathAsync", [start, finish]);
    public object? InvalidateNavigation() => Call<object?>("InvalidateNavigation", [])!;
}

public partial class PathfindingService2D : Service
{
    protected internal PathfindingService2D(Handle handle) : base(handle) { }
    public double EmptyCutoff
    {
        get => Get<double>("EmptyCutoff")!;
        set => Set("EmptyCutoff", value);
    }
    public Task<object?> ComputeRawPathAsync(Vector2 start, Vector2 finish, double? max_distance = null) => CallAsync<object?>("ComputeRawPathAsync", [start, finish, max_distance]);
    public Task<object?> ComputeSmoothPathAsync(Vector2 start, Vector2 finish, double? max_distance = null) => CallAsync<object?>("ComputeSmoothPathAsync", [start, finish, max_distance]);
    public object? CreatePath() => Call<object?>("CreatePath", [])!;
    public Task<object?> FindPathAsync(Vector2 start, Vector2 finish) => CallAsync<object?>("FindPathAsync", [start, finish]);
    public object? InvalidateNavigation() => Call<object?>("InvalidateNavigation", [])!;
}

public partial class Physics : Service
{
    protected internal Physics(Handle handle) : base(handle) { }
    public double BodyCount
    {
        get => Get<double>("BodyCount")!;
        set => Set("BodyCount", value);
    }
    public double CollisionSubsteps
    {
        get => Get<double>("CollisionSubsteps")!;
        set => Set("CollisionSubsteps", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Gravity
    {
        get => Get<double>("Gravity")!;
        set => Set("Gravity", value);
    }
    public double PhysicsThreadCount
    {
        get => Get<double>("PhysicsThreadCount")!;
        set => Set("PhysicsThreadCount", value);
    }
    public double SleepDelay
    {
        get => Get<double>("SleepDelay")!;
        set => Set("SleepDelay", value);
    }
    public double SleepThreshold
    {
        get => Get<double>("SleepThreshold")!;
        set => Set("SleepThreshold", value);
    }
}

public partial class PhysicsModel : Model
{
    protected internal PhysicsModel(Handle handle) : base(handle) { }
    public PhysicsModel() : base(Create("PhysicsModel")) { }
    public PhysicsModel(Instance? parent) : base(Create("PhysicsModel")) => Parent = parent!;
    public bool AerodynamicsEnabled
    {
        get => Get<bool>("AerodynamicsEnabled")!;
        set => Set("AerodynamicsEnabled", value);
    }
    public double DragMultiplier
    {
        get => Get<double>("DragMultiplier")!;
        set => Set("DragMultiplier", value);
    }
    public double GravityScale
    {
        get => Get<double>("GravityScale")!;
        set => Set("GravityScale", value);
    }
    public double InterpolationDelay
    {
        get => Get<double>("InterpolationDelay")!;
        set => Set("InterpolationDelay", value);
    }
    public bool InterpolationEnabled
    {
        get => Get<bool>("InterpolationEnabled")!;
        set => Set("InterpolationEnabled", value);
    }
    public double LiftMultiplier
    {
        get => Get<double>("LiftMultiplier")!;
        set => Set("LiftMultiplier", value);
    }
    public double MaxExtrapolationTime
    {
        get => Get<double>("MaxExtrapolationTime")!;
        set => Set("MaxExtrapolationTime", value);
    }
    public double MaxLinearVelocity
    {
        get => Get<double>("MaxLinearVelocity")!;
        set => Set("MaxLinearVelocity", value);
    }
    public double NetworkUpdateRate
    {
        get => Get<double>("NetworkUpdateRate")!;
        set => Set("NetworkUpdateRate", value);
    }
    public bool ReplicateVelocity
    {
        get => Get<bool>("ReplicateVelocity")!;
        set => Set("ReplicateVelocity", value);
    }
    public bool ServerAuthoritative
    {
        get => Get<bool>("ServerAuthoritative")!;
        set => Set("ServerAuthoritative", value);
    }
}

public partial class PhysicsService : Service
{
    protected internal PhysicsService(Handle handle) : base(handle) { }
    public object? CollisionGroupExists(string arg1) => Call<object?>("CollisionGroupExists", [arg1])!;
    public object? CollisionGroupSetCollidable(string arg1, string arg2, bool collide) => Call<object?>("CollisionGroupSetCollidable", [arg1, arg2, collide])!;
    public object? CollisionGroupsAreCollidable(string arg1, string arg2, bool collide) => Call<object?>("CollisionGroupsAreCollidable", [arg1, arg2, collide])!;
    public object? GetMaxCollisionGroups() => Call<object?>("GetMaxCollisionGroups", [])!;
    public object? GetRegisteredCollisionGroups() => Call<object?>("GetRegisteredCollisionGroups", [])!;
    public object? IsCollisionGroupDefault(string arg1) => Call<object?>("IsCollisionGroupDefault", [arg1])!;
    public object? IsCollisionGroupDoesNotCollide() => Call<object?>("IsCollisionGroupDoesNotCollide", [])!;
    public object? IsCollisionGroupNotCollide() => Call<object?>("IsCollisionGroupNotCollide", [])!;
    public object? IsCollisionGroupNotCollideWith() => Call<object?>("IsCollisionGroupNotCollideWith", [])!;
    public object? IsCollisionGroupRegistered(string arg1) => Call<object?>("IsCollisionGroupRegistered", [arg1])!;
    public object? OverlapParams() => Call<object?>("OverlapParams", [])!;
    public object? Raycast() => Call<object?>("Raycast", [])!;
    public object? RaycastParams() => Call<object?>("RaycastParams", [])!;
    public object? RegisterCollisionGroup(string name) => Call<object?>("RegisterCollisionGroup", [name])!;
    public object? RenameCollisionGroup(string name, string new_name) => Call<object?>("RenameCollisionGroup", [name, new_name])!;
    public object? UnregisterCollisionGroup(string name, string new_name) => Call<object?>("UnregisterCollisionGroup", [name, new_name])!;
}

public partial class PitchShiftSoundEffect : SoundEffect
{
    protected internal PitchShiftSoundEffect(Handle handle) : base(handle) { }
    public PitchShiftSoundEffect() : base(Create("PitchShiftSoundEffect")) { }
    public PitchShiftSoundEffect(Instance? parent) : base(Create("PitchShiftSoundEffect")) => Parent = parent!;
}

public partial class PlaneConstraint : Constraint
{
    protected internal PlaneConstraint(Handle handle) : base(handle) { }
    public PlaneConstraint() : base(Create("PlaneConstraint")) { }
    public PlaneConstraint(Instance? parent) : base(Create("PlaneConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class Player : Instance
{
    protected internal Player(Handle handle) : base(handle) { }
    public Backpack Backpack
    {
        get => Get<Backpack>("Backpack")!;
        set => Set("Backpack", value);
    }
    public Model? Character
    {
        get => Get<Model?>("Character")!;
        set => Set("Character", value);
    }
    public string CurrentScene
    {
        get => Get<string>("CurrentScene")!;
        set => Set("CurrentScene", value);
    }
    public string DisplayName
    {
        get => Get<string>("DisplayName")!;
        set => Set("DisplayName", value);
    }
    public double JumpPower
    {
        get => Get<double>("JumpPower")!;
        set => Set("JumpPower", value);
    }
    public bool Neutral
    {
        get => Get<bool>("Neutral")!;
        set => Set("Neutral", value);
    }
    public PlayerGui PlayerGui
    {
        get => Get<PlayerGui>("PlayerGui")!;
        set => Set("PlayerGui", value);
    }
    public PlayerScripts PlayerScripts
    {
        get => Get<PlayerScripts>("PlayerScripts")!;
        set => Set("PlayerScripts", value);
    }
    public object? ReplicationFocus
    {
        get => Get<object?>("ReplicationFocus")!;
        set => Set("ReplicationFocus", value);
    }
    public StarterGear StarterGear
    {
        get => Get<StarterGear>("StarterGear")!;
        set => Set("StarterGear", value);
    }
    public Team? Team
    {
        get => Get<Team?>("Team")!;
        set => Set("Team", value);
    }
    public Color3 TeamColor
    {
        get => Get<Color3>("TeamColor")!;
        set => Set("TeamColor", value);
    }
    public double UserId
    {
        get => Get<double>("UserId")!;
        set => Set("UserId", value);
    }
    public double WalkSpeed
    {
        get => Get<double>("WalkSpeed")!;
        set => Set("WalkSpeed", value);
    }
    public Signal CharacterAdded
    {
        get => Get<Signal>("CharacterAdded")!;
    }
    public Signal CharacterRemoving
    {
        get => Get<Signal>("CharacterRemoving")!;
    }
    public void ApplyImpulse(Vector3 impulse) => Call("ApplyImpulse", [impulse]);
    public double DistanceFromCharacter(Vector3 point) => Call<double>("DistanceFromCharacter", [point])!;
    public Mouse GetMouse() => Call<Mouse>("GetMouse", [])!;
    public double GetNetworkPing() => Call<double>("GetNetworkPing", [])!;
    public void Kick(string? message = null) => Call("Kick", [message]);
    public Model? LoadCharacter() => Call<Model?>("LoadCharacter", [])!;
    public Task<object?> LoadCharacterAsync() => CallAsync<object?>("LoadCharacterAsync", []);
    public Task<object?> RequestStreamAroundAsync(Vector3 stream_point, double? arg2 = null) => CallAsync<object?>("RequestStreamAroundAsync", [stream_point, arg2]);
    public void Teleport(CFrame destination) => Call("Teleport", [destination]);
}

public partial class PlayerGui : BasePlayerGui
{
    protected internal PlayerGui(Handle handle) : base(handle) { }
}

public partial class PlayerScripts : Instance
{
    protected internal PlayerScripts(Handle handle) : base(handle) { }
}

public partial class Players : Service
{
    protected internal Players(Handle handle) : base(handle) { }
    public Player? LocalPlayer
    {
        get => Get<Player?>("LocalPlayer")!;
        set => Set("LocalPlayer", value);
    }
    public Signal PlayerAdded
    {
        get => Get<Signal>("PlayerAdded")!;
    }
    public Signal PlayerRemoving
    {
        get => Get<Signal>("PlayerRemoving")!;
    }
    public Player? GetPlayerByUserId(double userId) => Call<Player?>("GetPlayerByUserId", [userId])!;
    public Player? GetPlayerFromCharacter(Model character) => Call<Player?>("GetPlayerFromCharacter", [character])!;
    /// <summary>Returns accessible Players service children.</summary>
    public Player[] GetPlayers() => Call<Player[]>("GetPlayers", [])!;
}

public partial class PlaytestService : Service
{
    protected internal PlaytestService(Handle handle) : base(handle) { }
    public double ClientCount
    {
        get => Get<double>("ClientCount")!;
        set => Set("ClientCount", value);
    }
    public double ClientProcessId
    {
        get => Get<double>("ClientProcessId")!;
        set => Set("ClientProcessId", value);
    }
    public bool IsRunning
    {
        get => Get<bool>("IsRunning")!;
        set => Set("IsRunning", value);
    }
    public bool IsSingleplayer
    {
        get => Get<bool>("IsSingleplayer")!;
        set => Set("IsSingleplayer", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public double LastExitCode
    {
        get => Get<double>("LastExitCode")!;
        set => Set("LastExitCode", value);
    }
    public string MapPath
    {
        get => Get<string>("MapPath")!;
        set => Set("MapPath", value);
    }
    public double ProcessId
    {
        get => Get<double>("ProcessId")!;
        set => Set("ProcessId", value);
    }
    public double ServerProcessId
    {
        get => Get<double>("ServerProcessId")!;
        set => Set("ServerProcessId", value);
    }
    public object? CreateInstance(params object?[] arguments) => Call<object?>("CreateInstance", arguments)!;
    public object? DestroyInstance(params object?[] arguments) => Call<object?>("DestroyInstance", arguments)!;
    public object? GetGameTree(params object?[] arguments) => Call<object?>("GetGameTree", arguments)!;
    public object? GetInstanceProperties(params object?[] arguments) => Call<object?>("GetInstanceProperties", arguments)!;
    public object? GetInstanceProperty(params object?[] arguments) => Call<object?>("GetInstanceProperty", arguments)!;
    public object? InsertInstances(params object?[] arguments) => Call<object?>("InsertInstances", arguments)!;
    public object? PollTreeRequest(params object?[] arguments) => Call<object?>("PollTreeRequest", arguments)!;
    public object? ReparentInstance(params object?[] arguments) => Call<object?>("ReparentInstance", arguments)!;
    public object? RequestCopyInstance(params object?[] arguments) => Call<object?>("RequestCopyInstance", arguments)!;
    public object? RequestCreateInstance(params object?[] arguments) => Call<object?>("RequestCreateInstance", arguments)!;
    public object? RequestDestroyInstance(params object?[] arguments) => Call<object?>("RequestDestroyInstance", arguments)!;
    public object? RequestGameTree(params object?[] arguments) => Call<object?>("RequestGameTree", arguments)!;
    public object? RequestInsertInstances(params object?[] arguments) => Call<object?>("RequestInsertInstances", arguments)!;
    public object? RequestInstanceProperties(params object?[] arguments) => Call<object?>("RequestInstanceProperties", arguments)!;
    public object? RequestProfilerStats(params object?[] arguments) => Call<object?>("RequestProfilerStats", arguments)!;
    public object? RequestReparentInstance(params object?[] arguments) => Call<object?>("RequestReparentInstance", arguments)!;
    public object? RequestSetInstanceProperty(params object?[] arguments) => Call<object?>("RequestSetInstanceProperty", arguments)!;
    public object? RequestSetInstanceReference(params object?[] arguments) => Call<object?>("RequestSetInstanceReference", arguments)!;
    public object? SetInstanceProperty(params object?[] arguments) => Call<object?>("SetInstanceProperty", arguments)!;
    public object? SetInstanceReference(params object?[] arguments) => Call<object?>("SetInstanceReference", arguments)!;
    public object? Start(string? map_path = null, bool? arg2 = null, bool? headless = null, bool? client_headless = null, bool? pause_on_error = null, object? arg6 = null, double? client_count = null) => Call<object?>("Start", [map_path, arg2, headless, client_headless, pause_on_error, arg6, client_count])!;
    public object? StartClient(string? address = null, double? port_number = null, bool? client_headless = null, bool? pause_on_error = null, object? arg5 = null, double? client_count = null) => Call<object?>("StartClient", [address, port_number, client_headless, pause_on_error, arg5, client_count])!;
    public object? StartServer(string? map_path = null, bool? headless = null, bool? pause_on_error = null) => Call<object?>("StartServer", [map_path, headless, pause_on_error])!;
    public object? StartSinglePlayer(string? map_path = null, bool? client_headless = null, bool? pause_on_error = null) => Call<object?>("StartSinglePlayer", [map_path, client_headless, pause_on_error])!;
    public object? Stop() => Call<object?>("Stop", [])!;
}

public partial class Plugin : Service
{
    protected internal Plugin(Handle handle) : base(handle) { }
    public double CallCount
    {
        get => Get<double>("CallCount")!;
        set => Set("CallCount", value);
    }
    public Signal Deactivation
    {
        get => Get<Signal>("Deactivation")!;
    }
    public Signal SettingChanged
    {
        get => Get<Signal>("SettingChanged")!;
    }
    public Signal ThemeChanged
    {
        get => Get<Signal>("ThemeChanged")!;
    }
    public Signal Unloading
    {
        get => Get<Signal>("Unloading")!;
    }
    public void Activate(bool? exclusiveMouse = null) => Call("Activate", [exclusiveMouse]);
    public object? Add(double arg1, double arg2) => Call<object?>("Add", [arg1, arg2])!;
    public DockWidgetPluginGui CreateDockWidgetPluginGui(string id, DockWidgetPluginGuiInfo info) => Call<DockWidgetPluginGui>("CreateDockWidgetPluginGui", [id, info])!;
    public Task<DockWidgetPluginGui> CreateDockWidgetPluginGuiAsync(string id, DockWidgetPluginGuiInfo info) => CallAsync<DockWidgetPluginGui>("CreateDockWidgetPluginGuiAsync", [id, info]);
    public PluginAction CreatePluginAction(string actionId, string? text = null, string? statusTip = null, string? icon = null, bool? allowBinding = null) => Call<PluginAction>("CreatePluginAction", [actionId, text, statusTip, icon, allowBinding])!;
    public PluginMenu CreatePluginMenu(object? id = null, string? title = null, string? icon = null) => Call<PluginMenu>("CreatePluginMenu", [id, title, icon])!;
    public PluginToolbar CreateToolbar(string name) => Call<PluginToolbar>("CreateToolbar", [name])!;
    public void Deactivate() => Call("Deactivate", []);
    public (bool, string?) DefineSetting(string key, object? definition = null) => Call<(bool, string?)>("DefineSetting", [key, definition])!;
    public object? Echo() => Call<object?>("Echo", [])!;
    public PluginAction? FindPluginAction(string id) => Call<PluginAction?>("FindPluginAction", [id])!;
    public Mouse GetMouse() => Call<Mouse>("GetMouse", [])!;
    public PluginAction[] GetPluginActions() => Call<PluginAction[]>("GetPluginActions", [])!;
    public object? GetPluginSetting(string arg1, string arg2) => Call<object?>("GetPluginSetting", [arg1, arg2])!;
    public object? GetRegisteredSettings() => Call<object?>("GetRegisteredSettings", [])!;
    public object? GetService(string className) => Call<object?>("GetService", [className])!;
    public object? GetSetting(string key, object? @default = null) => Call<object?>("GetSetting", [key, @default])!;
    public LuaTable GetSettings() => Call<LuaTable>("GetSettings", [])!;
    public string GetTheme() => Call<string>("GetTheme", [])!;
    public string[] GetThemes() => Call<string[]>("GetThemes", [])!;
    public bool IsActivated() => Call<bool>("IsActivated", [])!;
    public object? MakeColor(double arg1, double arg2, double arg3) => Call<object?>("MakeColor", [arg1, arg2, arg3])!;
    /// <summary>Registers an editor theme and switches to it.</summary>
    public void NewTheme(object? theme = null) => Call("NewTheme", [theme]);
    public void OpenScript(Instance script, double? line = null) => Call("OpenScript", [script, line]);
    public (bool, string?) RegisterSetting(string key, object? definition = null) => Call<(bool, string?)>("RegisterSetting", [key, definition])!;
    public void SelectRibbonTool(Enum.RibbonTool tool) => Call("SelectRibbonTool", [tool]);
    public object? SetPluginSetting(string arg1, string arg2) => Call<object?>("SetPluginSetting", [arg1, arg2])!;
    public (bool, string?) SetSetting(string key, object? value = null) => Call<(bool, string?)>("SetSetting", [key, value])!;
    /// <summary>Switches the editor theme for this session.</summary>
    public (bool, string?) SetTheme(string name) => Call<(bool, string?)>("SetTheme", [name])!;
}

public partial class PluginAction : Instance
{
    protected internal PluginAction(Handle handle) : base(handle) { }
    public string ActionId
    {
        get => Get<string>("ActionId")!;
        set => Set("ActionId", value);
    }
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public bool AllowBinding
    {
        get => Get<bool>("AllowBinding")!;
        set => Set("AllowBinding", value);
    }
    public Signal Click
    {
        get => Get<Signal>("Click")!;
    }
    public Signal Clicked
    {
        get => Get<Signal>("Clicked")!;
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string Icon
    {
        get => Get<string>("Icon")!;
        set => Set("Icon", value);
    }
    public string Shortcut
    {
        get => Get<string>("Shortcut")!;
        set => Set("Shortcut", value);
    }
    public string StatusTip
    {
        get => Get<string>("StatusTip")!;
        set => Set("StatusTip", value);
    }
    public string Text
    {
        get => Get<string>("Text")!;
        set => Set("Text", value);
    }
    public string ToolTip
    {
        get => Get<string>("ToolTip")!;
        set => Set("ToolTip", value);
    }
    public Signal Triggered
    {
        get => Get<Signal>("Triggered")!;
    }
    public void SetActive(bool active) => Call("SetActive", [active]);
    public void Trigger() => Call("Trigger", []);
}

public partial class PluginMarketplace : Service
{
    protected internal PluginMarketplace(Handle handle) : base(handle) { }
    public object? GetPlugins() => Call<object?>("GetPlugins", [])!;
}

public partial class PluginMenu : Instance
{
    protected internal PluginMenu(Handle handle) : base(handle) { }
    public string Icon
    {
        get => Get<string>("Icon")!;
        set => Set("Icon", value);
    }
    public string Title
    {
        get => Get<string>("Title")!;
        set => Set("Title", value);
    }
    public void AddAction(PluginAction action) => Call("AddAction", [action]);
    public void AddMenu(PluginMenu menu) => Call("AddMenu", [menu]);
    public PluginAction AddNewAction(string actionId, string? text = null, string? icon = null) => Call<PluginAction>("AddNewAction", [actionId, text, icon])!;
    public void AddSeparator() => Call("AddSeparator", []);
    public void Clear() => Call("Clear", []);
    public Task<object?> ShowAsync() => CallAsync<object?>("ShowAsync", []);
}

public partial class PluginToolbar : Instance
{
    protected internal PluginToolbar(Handle handle) : base(handle) { }
    public string Title
    {
        get => Get<string>("Title")!;
        set => Set("Title", value);
    }
    public PluginToolbarButton CreateButton(string buttonId, string? tooltip = null, string? icon = null, string? text = null) => Call<PluginToolbarButton>("CreateButton", [buttonId, tooltip, icon, text])!;
}

public partial class PluginToolbarButton : Instance
{
    protected internal PluginToolbarButton(Handle handle) : base(handle) { }
    public string ActionId
    {
        get => Get<string>("ActionId")!;
        set => Set("ActionId", value);
    }
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public bool AllowBinding
    {
        get => Get<bool>("AllowBinding")!;
        set => Set("AllowBinding", value);
    }
    public Signal Click
    {
        get => Get<Signal>("Click")!;
    }
    public bool ClickableWhenViewportHidden
    {
        get => Get<bool>("ClickableWhenViewportHidden")!;
        set => Set("ClickableWhenViewportHidden", value);
    }
    public Signal Clicked
    {
        get => Get<Signal>("Clicked")!;
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string Icon
    {
        get => Get<string>("Icon")!;
        set => Set("Icon", value);
    }
    public string Shortcut
    {
        get => Get<string>("Shortcut")!;
        set => Set("Shortcut", value);
    }
    public string StatusTip
    {
        get => Get<string>("StatusTip")!;
        set => Set("StatusTip", value);
    }
    public string Text
    {
        get => Get<string>("Text")!;
        set => Set("Text", value);
    }
    public string ToolTip
    {
        get => Get<string>("ToolTip")!;
        set => Set("ToolTip", value);
    }
    public Signal Triggered
    {
        get => Get<Signal>("Triggered")!;
    }
    public void SetActive(bool active) => Call("SetActive", [active]);
}

public partial class PointLight : Light
{
    protected internal PointLight(Handle handle) : base(handle) { }
    public PointLight() : base(Create("PointLight")) { }
    public PointLight(Instance? parent) : base(Create("PointLight")) => Parent = parent!;
    public new object? Brightness
    {
        get => Get<object?>("Brightness")!;
        set => Set("Brightness", value);
    }
    public new object? Color
    {
        get => Get<object?>("Color")!;
        set => Set("Color", value);
    }
    public new object? Cookie
    {
        get => Get<object?>("Cookie")!;
        set => Set("Cookie", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public new object? IESProfile
    {
        get => Get<object?>("IESProfile")!;
        set => Set("IESProfile", value);
    }
    public new object? LastError
    {
        get => Get<object?>("LastError")!;
        set => Set("LastError", value);
    }
    public double Range
    {
        get => Get<double>("Range")!;
        set => Set("Range", value);
    }
    public new object? Shadows
    {
        get => Get<object?>("Shadows")!;
        set => Set("Shadows", value);
    }
}

public partial class PointLight2D : WorldObject2D
{
    protected internal PointLight2D(Handle handle) : base(handle) { }
    public PointLight2D() : base(Create("PointLight2D")) { }
    public PointLight2D(Instance? parent) : base(Create("PointLight2D")) => Parent = parent!;
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public double Range
    {
        get => Get<double>("Range")!;
        set => Set("Range", value);
    }
}

public partial class Pose : Instance
{
    protected internal Pose(Handle handle) : base(handle) { }
    public Pose() : base(Create("Pose")) { }
    public Pose(Instance? parent) : base(Create("Pose")) => Parent = parent!;
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public double Weight
    {
        get => Get<double>("Weight")!;
        set => Set("Weight", value);
    }
    public object? AddSubPose() => Call<object?>("AddSubPose", [])!;
    public object? GetSubPoses() => Call<object?>("GetSubPoses", [])!;
    public object? RemoveSubPose() => Call<object?>("RemoveSubPose", [])!;
}

public partial class PostProcess : Instance
{
    protected internal PostProcess(Handle handle) : base(handle) { }
    public PostProcess() : base(Create("PostProcess")) { }
    public PostProcess(Instance? parent) : base(Create("PostProcess")) => Parent = parent!;
    public bool Compiled
    {
        get => Get<bool>("Compiled")!;
        set => Set("Compiled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public double Priority
    {
        get => Get<double>("Priority")!;
        set => Set("Priority", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
    public object? GetUniform(string name) => Call<object?>("GetUniform", [name])!;
    public object? GetUniforms() => Call<object?>("GetUniforms", [])!;
    public bool RemoveUniform(string name) => Call<bool>("RemoveUniform", [name])!;
    public void SetTexture(string name, Image image, bool? srgb = null) => Call("SetTexture", [name, image, srgb]);
    public void SetUniform(string name, object? value) => Call("SetUniform", [name, value]);
}

public partial class PostProcess2D : Instance
{
    protected internal PostProcess2D(Handle handle) : base(handle) { }
    public PostProcess2D() : base(Create("PostProcess2D")) { }
    public PostProcess2D(Instance? parent) : base(Create("PostProcess2D")) => Parent = parent!;
    public bool Compiled
    {
        get => Get<bool>("Compiled")!;
        set => Set("Compiled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public double Priority
    {
        get => Get<double>("Priority")!;
        set => Set("Priority", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
    public object? GetUniform(string name) => Call<object?>("GetUniform", [name])!;
    public object? GetUniforms() => Call<object?>("GetUniforms", [])!;
    public bool RemoveUniform(string name) => Call<bool>("RemoveUniform", [name])!;
    public void SetTexture(string name, Image image, bool? srgb = null) => Call("SetTexture", [name, image, srgb]);
    public void SetUniform(string name, object? value) => Call("SetUniform", [name, value]);
}

public partial class PrismaticConstraint : Constraint
{
    protected internal PrismaticConstraint(Handle handle) : base(handle) { }
    public PrismaticConstraint() : base(Create("PrismaticConstraint")) { }
    public PrismaticConstraint(Instance? parent) : base(Create("PrismaticConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class PrismaticConstraint2D : Constraint2D
{
    protected internal PrismaticConstraint2D(Handle handle) : base(handle) { }
    public PrismaticConstraint2D() : base(Create("PrismaticConstraint2D")) { }
    public PrismaticConstraint2D(Instance? parent) : base(Create("PrismaticConstraint2D")) => Parent = parent!;
}

public partial class ProfilerService : Service
{
    protected internal ProfilerService(Handle handle) : base(handle) { }
    public bool CollectionEnabled
    {
        get => Get<bool>("CollectionEnabled")!;
        set => Set("CollectionEnabled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double FPS
    {
        get => Get<double>("FPS")!;
        set => Set("FPS", value);
    }
    public double FrameCount
    {
        get => Get<double>("FrameCount")!;
        set => Set("FrameCount", value);
    }
    public double FrameTime
    {
        get => Get<double>("FrameTime")!;
        set => Set("FrameTime", value);
    }
    public bool Paused
    {
        get => Get<bool>("Paused")!;
        set => Set("Paused", value);
    }
    public bool TrackingEnabled
    {
        get => Get<bool>("TrackingEnabled")!;
        set => Set("TrackingEnabled", value);
    }
    public object? FindService(string arg1) => Call<object?>("FindService", [arg1])!;
    public object? GetAnimationStats() => Call<object?>("GetAnimationStats", [])!;
    public object? GetAssetStats() => Call<object?>("GetAssetStats", [])!;
    public object? GetAudioStats() => Call<object?>("GetAudioStats", [])!;
    public object? GetFrameRecord() => Call<object?>("GetFrameRecord", [])!;
    public object? GetFrameStats(bool arg1) => Call<object?>("GetFrameStats", [arg1])!;
    public object? GetFrameTimes() => Call<object?>("GetFrameTimes", [])!;
    public object? GetGCStats() => Call<object?>("GetGCStats", [])!;
    public object? GetInstanceStats() => Call<object?>("GetInstanceStats", [])!;
    public object? GetMemoryStats() => Call<object?>("GetMemoryStats", [])!;
    public object? GetMeshStats() => Call<object?>("GetMeshStats", [])!;
    public object? GetObjectStats() => Call<object?>("GetObjectStats", [])!;
    public object? GetScripts() => Call<object?>("GetScripts", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? GetThreadHistory() => Call<object?>("GetThreadHistory", [])!;
    public object? GetThreadStats() => Call<object?>("GetThreadStats", [])!;
    public object? GetThreads() => Call<object?>("GetThreads", [])!;
    public object? GetUnparentedInstances() => Call<object?>("GetUnparentedInstances", [])!;
    public object? GetZoneHistory(string name) => Call<object?>("GetZoneHistory", [name])!;
    public object? GetZoneStats(string arg1) => Call<object?>("GetZoneStats", [arg1])!;
    public object? Pause() => Call<object?>("Pause", [])!;
    public object? Resume() => Call<object?>("Resume", [])!;
    public object? SetCollectionEnabled(bool on) => Call<object?>("SetCollectionEnabled", [on])!;
    public object? SetEnabled(bool arg1) => Call<object?>("SetEnabled", [arg1])!;
    public object? SetGCProfilingEnabled(bool arg1) => Call<object?>("SetGCProfilingEnabled", [arg1])!;
    public object? SetPaused(bool arg1) => Call<object?>("SetPaused", [arg1])!;
    public object? SetTrackingEnabled(bool arg1) => Call<object?>("SetTrackingEnabled", [arg1])!;
}

public partial class Project : Service
{
    protected internal Project(Handle handle) : base(handle) { }
    public object? CopyPathWindow(string arg1) => Call<object?>("CopyPathWindow", [arg1])!;
    public object? CreateProject(string name, string folder_path, string? description, string? icon, bool? enable_git, double dimension) => Call<object?>("CreateProject", [name, folder_path, description, icon, enable_git, dimension])!;
    public object? DeleteProject(string arg1) => Call<object?>("DeleteProject", [arg1])!;
    public object? ExitEditor(bool? arg1 = null) => Call<object?>("ExitEditor", [arg1])!;
    public object? GetActiveProject() => Call<object?>("GetActiveProject", [])!;
    public object? GetGameSettings() => Call<object?>("GetGameSettings", [])!;
    public object? GetProject(string path) => Call<object?>("GetProject", [path])!;
    public object? GetProjectBackups() => Call<object?>("GetProjectBackups", [])!;
    public object? GetProjectEntries(string path) => Call<object?>("GetProjectEntries", [path])!;
    public Task<object?> GetProjectEntriesAsync(string path) => CallAsync<object?>("GetProjectEntriesAsync", [path]);
    public object? GetProjects() => Call<object?>("GetProjects", [])!;
    public object? GetSaveBlock() => Call<object?>("GetSaveBlock", [])!;
    public object? HasUnsavedChanges() => Call<object?>("HasUnsavedChanges", [])!;
    public object? IsDirectory(string arg1) => Call<object?>("IsDirectory", [arg1])!;
    public object? KeepEditorSceneHelper() => Call<object?>("KeepEditorSceneHelper", [])!;
    public object? OpenProject(string arg1) => Call<object?>("OpenProject", [arg1])!;
    public object? OpenProjectWindow(string path, bool? arg2 = null) => Call<object?>("OpenProjectWindow", [path, arg2])!;
    public object? PathExists(string arg1) => Call<object?>("PathExists", [arg1])!;
    public object? RegisterProject(string arg1, string arg2) => Call<object?>("RegisterProject", [arg1, arg2])!;
    public object? RestoreProjectBackup(string arg1) => Call<object?>("RestoreProjectBackup", [arg1])!;
    public object? ResumeAutoSave() => Call<object?>("ResumeAutoSave", [])!;
    public object? SaveProject() => Call<object?>("SaveProject", [])!;
    public object? SetActiveProject(string path) => Call<object?>("SetActiveProject", [path])!;
    public object? SetGameSettings(string arg1, string arg2, string? arg3 = null, bool? arg4 = null, double? arg5 = null, string? arg6 = null, bool? arg7 = null, string? arg8 = null, double? arg9 = null, string? arg10 = null, double? arg11 = null, string? arg12 = null, string? arg13 = null, string? arg14 = null, string? arg15 = null, string? arg16 = null, string? arg17 = null, bool? arg18 = null, bool? arg19 = null, bool? arg20 = null, double? arg21 = null, double? arg22 = null, double? arg23 = null) => Call<object?>("SetGameSettings", [arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17, arg18, arg19, arg20, arg21, arg22, arg23])!;
    public object? UpdateProject(string arg1, string arg2, string? arg3 = null, string? arg4 = null) => Call<object?>("UpdateProject", [arg1, arg2, arg3, arg4])!;
}

public partial class ProjectedDecal : Instance
{
    protected internal ProjectedDecal(Handle handle) : base(handle) { }
    public ProjectedDecal() : base(Create("ProjectedDecal")) { }
    public ProjectedDecal(Instance? parent) : base(Create("ProjectedDecal")) => Parent = parent!;
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public bool CastShadows
    {
        get => Get<bool>("CastShadows")!;
        set => Set("CastShadows", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
    public string Texture
    {
        get => Get<string>("Texture")!;
        set => Set("Texture", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double TriangleCount
    {
        get => Get<double>("TriangleCount")!;
        set => Set("TriangleCount", value);
    }
    public double ZOffset
    {
        get => Get<double>("ZOffset")!;
        set => Set("ZOffset", value);
    }
}

public partial class ProximityPrompt : Instance
{
    protected internal ProximityPrompt(Handle handle) : base(handle) { }
    public ProximityPrompt() : base(Create("ProximityPrompt")) { }
    public ProximityPrompt(Instance? parent) : base(Create("ProximityPrompt")) => Parent = parent!;
    public string ActionText
    {
        get => Get<string>("ActionText")!;
        set => Set("ActionText", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double HoldDuration
    {
        get => Get<double>("HoldDuration")!;
        set => Set("HoldDuration", value);
    }
    public double HoldProgress
    {
        get => Get<double>("HoldProgress")!;
        set => Set("HoldProgress", value);
    }
    public object? KeyCode
    {
        get => Get<object?>("KeyCode")!;
        set => Set("KeyCode", value);
    }
    public double MaxActivationDistance
    {
        get => Get<double>("MaxActivationDistance")!;
        set => Set("MaxActivationDistance", value);
    }
    public string ObjectText
    {
        get => Get<string>("ObjectText")!;
        set => Set("ObjectText", value);
    }
    public Signal PromptButtonHoldBegan
    {
        get => Get<Signal>("PromptButtonHoldBegan")!;
    }
    public Signal PromptButtonHoldEnded
    {
        get => Get<Signal>("PromptButtonHoldEnded")!;
    }
    public Signal PromptHidden
    {
        get => Get<Signal>("PromptHidden")!;
    }
    public Signal PromptShown
    {
        get => Get<Signal>("PromptShown")!;
    }
    public Signal Triggered
    {
        get => Get<Signal>("Triggered")!;
    }
}

public partial class RayValue : ValueBase
{
    protected internal RayValue(Handle handle) : base(handle) { }
    public RayValue() : base(Create("RayValue")) { }
    public RayValue(Instance? parent) : base(Create("RayValue")) => Parent = parent!;
    public Ray Value
    {
        get => Get<Ray>("Value")!;
        set => Set("Value", value);
    }
}

public partial class ReflectionProbe : Instance
{
    protected internal ReflectionProbe(Handle handle) : base(handle) { }
    public ReflectionProbe() : base(Create("ReflectionProbe")) { }
    public ReflectionProbe(Instance? parent) : base(Create("ReflectionProbe")) => Parent = parent!;
    public double BlendDistance
    {
        get => Get<double>("BlendDistance")!;
        set => Set("BlendDistance", value);
    }
    public bool BoxProjection
    {
        get => Get<bool>("BoxProjection")!;
        set => Set("BoxProjection", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Intensity
    {
        get => Get<double>("Intensity")!;
        set => Set("Intensity", value);
    }
    public double RefreshInterval
    {
        get => Get<double>("RefreshInterval")!;
        set => Set("RefreshInterval", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
}

public partial class ReflectionProbeEffect : LightingEffect
{
    protected internal ReflectionProbeEffect(Handle handle) : base(handle) { }
    public ReflectionProbeEffect() : base(Create("ReflectionProbeEffect")) { }
    public ReflectionProbeEffect(Instance? parent) : base(Create("ReflectionProbeEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect_
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class ReflectionService : Service
{
    protected internal ReflectionService(Handle handle) : base(handle) { }
    public object? GetClass(string class_name) => Call<object?>("GetClass", [class_name])!;
    public object? GetClasses() => Call<object?>("GetClasses", [])!;
    public object? GetEnums() => Call<object?>("GetEnums", [])!;
    public object? GetEventsOfClass(string class_name) => Call<object?>("GetEventsOfClass", [class_name])!;
    public object? GetMethodsOfClass() => Call<object?>("GetMethodsOfClass", [])!;
    public object? GetPropertiesOfClass() => Call<object?>("GetPropertiesOfClass", [])!;
}

public partial class RemoteEvent : Instance
{
    protected internal RemoteEvent(Handle handle) : base(handle) { }
    public RemoteEvent() : base(Create("RemoteEvent")) { }
    public RemoteEvent(Instance? parent) : base(Create("RemoteEvent")) => Parent = parent!;
    public double RateLimit
    {
        get => Get<double>("RateLimit")!;
        set => Set("RateLimit", value);
    }
    public Signal OnClientEvent
    {
        get => Get<Signal>("OnClientEvent")!;
    }
    public Signal OnServerEvent
    {
        get => Get<Signal>("OnServerEvent")!;
    }
    public object? FireAllClients(params object?[] arguments) => Call<object?>("FireAllClients", arguments)!;
    public object? FireClient(params object?[] arguments) => Call<object?>("FireClient", arguments)!;
    public object? FireServer(params object?[] arguments) => Call<object?>("FireServer", arguments)!;
}

public partial class RemoteFunction : Instance
{
    protected internal RemoteFunction(Handle handle) : base(handle) { }
    public RemoteFunction() : base(Create("RemoteFunction")) { }
    public RemoteFunction(Instance? parent) : base(Create("RemoteFunction")) => Parent = parent!;
    public double RateLimit
    {
        get => Get<double>("RateLimit")!;
        set => Set("RateLimit", value);
    }
    public Delegate? OnClientInvoke
    {
        set => Set("OnClientInvoke", value);
    }
    public Delegate? OnServerInvoke
    {
        set => Set("OnServerInvoke", value);
    }
    public Task<object?> InvokeClientAsync(params object?[] arguments) => CallAsync<object?>("InvokeClient", arguments);
    public Task<object?> InvokeClientsAsync(params object?[] arguments) => CallAsync<object?>("InvokeClients", arguments);
    public Task<object?> InvokeServerAsync(params object?[] arguments) => CallAsync<object?>("InvokeServer", arguments);
}

public partial class RenderQualityEffect : LightingEffect
{
    protected internal RenderQualityEffect(Handle handle) : base(handle) { }
    public RenderQualityEffect() : base(Create("RenderQualityEffect")) { }
    public RenderQualityEffect(Instance? parent) : base(Create("RenderQualityEffect")) => Parent = parent!;
}

public partial class RenderSettings : Service
{
    protected internal RenderSettings(Handle handle) : base(handle) { }
    public string AmbientOcclusion
    {
        get => Get<string>("AmbientOcclusion")!;
        set => Set("AmbientOcclusion", value);
    }
    public string AntiAliasing
    {
        get => Get<string>("AntiAliasing")!;
        set => Set("AntiAliasing", value);
    }
    public string AutomaticLOD
    {
        get => Get<string>("AutomaticLOD")!;
        set => Set("AutomaticLOD", value);
    }
    public string Backend
    {
        get => Get<string>("Backend")!;
        set => Set("Backend", value);
    }
    public string Bloom
    {
        get => Get<string>("Bloom")!;
        set => Set("Bloom", value);
    }
    public string DynamicResolution
    {
        get => Get<string>("DynamicResolution")!;
        set => Set("DynamicResolution", value);
    }
    public double LODPixelError
    {
        get => Get<double>("LODPixelError")!;
        set => Set("LODPixelError", value);
    }
    public double MaxFPS
    {
        get => Get<double>("MaxFPS")!;
        set => Set("MaxFPS", value);
    }
    public string MobileOptimizations
    {
        get => Get<string>("MobileOptimizations")!;
        set => Set("MobileOptimizations", value);
    }
    public string OcclusionCulling
    {
        get => Get<string>("OcclusionCulling")!;
        set => Set("OcclusionCulling", value);
    }
    public bool Potato
    {
        get => Get<bool>("Potato")!;
        set => Set("Potato", value);
    }
    public string PresentMode
    {
        get => Get<string>("PresentMode")!;
        set => Set("PresentMode", value);
    }
    public double RenderScale
    {
        get => Get<double>("RenderScale")!;
        set => Set("RenderScale", value);
    }
    public string ScreenReflections
    {
        get => Get<string>("ScreenReflections")!;
        set => Set("ScreenReflections", value);
    }
    public string ShadowQuality
    {
        get => Get<string>("ShadowQuality")!;
        set => Set("ShadowQuality", value);
    }
    public double SmallObjectPixels
    {
        get => Get<double>("SmallObjectPixels")!;
        set => Set("SmallObjectPixels", value);
    }
    public bool VSync
    {
        get => Get<bool>("VSync")!;
        set => Set("VSync", value);
    }
}

public partial class ReplicatedFirst : Service
{
    protected internal ReplicatedFirst(Handle handle) : base(handle) { }
}

public partial class ReplicatedStorage : Service
{
    protected internal ReplicatedStorage(Handle handle) : base(handle) { }
}

public partial class ReplicatorService : Service
{
    protected internal ReplicatorService(Handle handle) : base(handle) { }
    public bool AllowClientOwnershipRequests
    {
        get => Get<bool>("AllowClientOwnershipRequests")!;
        set => Set("AllowClientOwnershipRequests", value);
    }
    public bool AutoReconnect
    {
        get => Get<bool>("AutoReconnect")!;
        set => Set("AutoReconnect", value);
    }
    public double BandwidthBudget
    {
        get => Get<double>("BandwidthBudget")!;
        set => Set("BandwidthBudget", value);
    }
    public double CharacterSpeedTolerance
    {
        get => Get<double>("CharacterSpeedTolerance")!;
        set => Set("CharacterSpeedTolerance", value);
    }
    public bool CheckCharacterSpeed
    {
        get => Get<bool>("CheckCharacterSpeed")!;
        set => Set("CheckCharacterSpeed", value);
    }
    public bool Connected
    {
        get => Get<bool>("Connected")!;
        set => Set("Connected", value);
    }
    public string DisconnectCode
    {
        get => Get<string>("DisconnectCode")!;
        set => Set("DisconnectCode", value);
    }
    public string DisconnectReason
    {
        get => Get<string>("DisconnectReason")!;
        set => Set("DisconnectReason", value);
    }
    public string IceServers
    {
        get => Get<string>("IceServers")!;
        set => Set("IceServers", value);
    }
    public double InterpolationDelayTicks
    {
        get => Get<double>("InterpolationDelayTicks")!;
        set => Set("InterpolationDelayTicks", value);
    }
    public bool IsReconnecting
    {
        get => Get<bool>("IsReconnecting")!;
        set => Set("IsReconnecting", value);
    }
    public double LODFarInterval
    {
        get => Get<double>("LODFarInterval")!;
        set => Set("LODFarInterval", value);
    }
    public double LODNearFraction
    {
        get => Get<double>("LODNearFraction")!;
        set => Set("LODNearFraction", value);
    }
    public double MaxPlayers
    {
        get => Get<double>("MaxPlayers")!;
        set => Set("MaxPlayers", value);
    }
    public string P2PIdentity
    {
        get => Get<string>("P2PIdentity")!;
        set => Set("P2PIdentity", value);
    }
    public double ReconnectGracePeriod
    {
        get => Get<double>("ReconnectGracePeriod")!;
        set => Set("ReconnectGracePeriod", value);
    }
    public double RelevancyDistance
    {
        get => Get<double>("RelevancyDistance")!;
        set => Set("RelevancyDistance", value);
    }
    public bool RequireJoinToken
    {
        get => Get<bool>("RequireJoinToken")!;
        set => Set("RequireJoinToken", value);
    }
    public bool SceneReady
    {
        get => Get<bool>("SceneReady")!;
        set => Set("SceneReady", value);
    }
    public double SendRate
    {
        get => Get<double>("SendRate")!;
        set => Set("SendRate", value);
    }
    public double SnapshotRate
    {
        get => Get<double>("SnapshotRate")!;
        set => Set("SnapshotRate", value);
    }
    public double TeleportThreshold
    {
        get => Get<double>("TeleportThreshold")!;
        set => Set("TeleportThreshold", value);
    }
    public Signal Disconnected
    {
        get => Get<Signal>("Disconnected")!;
    }
    public Signal EventReceived
    {
        get => Get<Signal>("EventReceived")!;
    }
    public Signal Reconnected
    {
        get => Get<Signal>("Reconnected")!;
    }
    public Signal Reconnecting
    {
        get => Get<Signal>("Reconnecting")!;
    }
    public Signal RemoteRateLimited
    {
        get => Get<Signal>("RemoteRateLimited")!;
    }
    public object? AddPlayerToGroup() => Call<object?>("AddPlayerToGroup", [])!;
    public object? AssignOwnership() => Call<object?>("AssignOwnership", [])!;
    public ReplicatorService? ConnectClient(string? address = null, double? port = null) => Call<ReplicatorService?>("ConnectClient", [address, port])!;
    public ReplicatorService? ConnectP2P(string name, string? signalingAddress = null, double? signalingPort = null) => Call<ReplicatorService?>("ConnectP2P", [name, signalingAddress, signalingPort])!;
    public object? CreateNetworkEmulator(params object?[] arguments) => Call<object?>("CreateNetworkEmulator", arguments)!;
    public object? GetActiveReplicator() => Call<object?>("GetActiveReplicator", [])!;
    /// <summary>Ping, quality, traffic and transport of one connection.</summary>
    public LuaTable? GetConnectionStats(Player? player = null) => Call<LuaTable?>("GetConnectionStats", [player])!;
    public object? GetStats() => Call<object?>("GetStats", [])!;
    public object? IsPlayerInGroup() => Call<object?>("IsPlayerInGroup", [])!;
    public object? OnEvent(string name) => Call<object?>("OnEvent", [name])!;
    public object? Register() => Call<object?>("Register", [])!;
    public object? RegisterSchema(string class_name) => Call<object?>("RegisterSchema", [class_name])!;
    public object? RemovePlayerFromGroup() => Call<object?>("RemovePlayerFromGroup", [])!;
    public object? ReplicateTo() => Call<object?>("ReplicateTo", [])!;
    public object? SendEvent(params object?[] arguments) => Call<object?>("SendEvent", arguments)!;
    public object? SendEventTo(params object?[] arguments) => Call<object?>("SendEventTo", arguments)!;
    public object? SetClientEventAllowed(string name, bool arg2) => Call<object?>("SetClientEventAllowed", [name, arg2])!;
    public object? SetJoinToken(string token) => Call<object?>("SetJoinToken", [token])!;
    /// <summary>Server-only: disconnect every player with ServerShutdown.</summary>
    public void Shutdown(string? reason = null) => Call("Shutdown", [reason]);
    public ReplicatorService? StartP2PHost(string name, string? signalingAddress = null, double? signalingPort = null) => Call<ReplicatorService?>("StartP2PHost", [name, signalingAddress, signalingPort])!;
    public ReplicatorService? StartServer(string? address = null, double? port = null, LuaTable? options = null) => Call<ReplicatorService?>("StartServer", [address, port, options])!;
    public ReplicatorService? StartSignalingServer(string? address = null, double? port = null) => Call<ReplicatorService?>("StartSignalingServer", [address, port])!;
    public object? Stop() => Call<object?>("Stop", [])!;
    public object? StopReplicatingTo() => Call<object?>("StopReplicatingTo", [])!;
    public object? Unregister() => Call<object?>("Unregister", [])!;
}

public partial class ReverbSoundEffect : SoundEffect
{
    protected internal ReverbSoundEffect(Handle handle) : base(handle) { }
    public ReverbSoundEffect() : base(Create("ReverbSoundEffect")) { }
    public ReverbSoundEffect(Instance? parent) : base(Create("ReverbSoundEffect")) => Parent = parent!;
}

public partial class RigidBody2D : Model2D
{
    protected internal RigidBody2D(Handle handle) : base(handle) { }
    public RigidBody2D() : base(Create("RigidBody2D")) { }
    public RigidBody2D(Instance? parent) : base(Create("RigidBody2D")) => Parent = parent!;
}

public partial class RigidConstraint : Constraint
{
    protected internal RigidConstraint(Handle handle) : base(handle) { }
    public RigidConstraint() : base(Create("RigidConstraint")) { }
    public RigidConstraint(Instance? parent) : base(Create("RigidConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class RodConstraint : Constraint
{
    protected internal RodConstraint(Handle handle) : base(handle) { }
    public RodConstraint() : base(Create("RodConstraint")) { }
    public RodConstraint(Instance? parent) : base(Create("RodConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class RopeConstraint : Constraint
{
    protected internal RopeConstraint(Handle handle) : base(handle) { }
    public RopeConstraint() : base(Create("RopeConstraint")) { }
    public RopeConstraint(Instance? parent) : base(Create("RopeConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool CanCollide
    {
        get => Get<bool>("CanCollide")!;
        set => Set("CanCollide", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Length
    {
        get => Get<double>("Length")!;
        set => Set("Length", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
}

public partial class RopeConstraint2D : Constraint2D
{
    protected internal RopeConstraint2D(Handle handle) : base(handle) { }
    public RopeConstraint2D() : base(Create("RopeConstraint2D")) { }
    public RopeConstraint2D(Instance? parent) : base(Create("RopeConstraint2D")) => Parent = parent!;
}

public partial class RotationController : Instance
{
    protected internal RotationController(Handle handle) : base(handle) { }
    public RotationController() : base(Create("RotationController")) { }
    public RotationController(Instance? parent) : base(Create("RotationController")) => Parent = parent!;
    public bool FaceMovement
    {
        get => Get<bool>("FaceMovement")!;
        set => Set("FaceMovement", value);
    }
    public double TargetYaw
    {
        get => Get<double>("TargetYaw")!;
        set => Set("TargetYaw", value);
    }
    public double TurnRate
    {
        get => Get<double>("TurnRate")!;
        set => Set("TurnRate", value);
    }
    public double Yaw
    {
        get => Get<double>("Yaw")!;
        set => Set("Yaw", value);
    }
}

public partial class RunService : Service
{
    protected internal RunService(Handle handle) : base(handle) { }
    public Signal Heartbeat
    {
        get => Get<Signal>("Heartbeat")!;
    }
    public Signal PostSimulation
    {
        get => Get<Signal>("PostSimulation")!;
    }
    public Signal PreRender
    {
        get => Get<Signal>("PreRender")!;
    }
    public Signal PreSimulation
    {
        get => Get<Signal>("PreSimulation")!;
    }
    public Signal RenderStepped
    {
        get => Get<Signal>("RenderStepped")!;
    }
    public Signal Stepped
    {
        get => Get<Signal>("Stepped")!;
    }
    /// <summary>Bind a render-step callback; priority may be omitted.</summary>
    public void BindToRenderStep(string name, object? priorityOrCallback, Delegate callback) => Call("BindToRenderStep", [name, priorityOrCallback, callback]);
    public bool IsClient() => Call<bool>("IsClient", [])!;
    public bool IsEdit() => Call<bool>("IsEdit", [])!;
    public bool IsRunning() => Call<bool>("IsRunning", [])!;
    public Task<bool> IsRunningAsync() => CallAsync<bool>("IsRunningAsync", []);
    public bool IsServer() => Call<bool>("IsServer", [])!;
    public bool IsSingleplayer() => Call<bool>("IsSingleplayer", [])!;
    public bool IsStandalone() => Call<bool>("IsStandalone", [])!;
    public bool IsStudio() => Call<bool>("IsStudio", [])!;
    public void UnbindFromRenderStep(string name) => Call("UnbindFromRenderStep", [name]);
}

public partial class SSAOEffect : LightingEffect
{
    protected internal SSAOEffect(Handle handle) : base(handle) { }
    public SSAOEffect() : base(Create("SSAOEffect")) { }
    public SSAOEffect(Instance? parent) : base(Create("SSAOEffect")) => Parent = parent!;
    public object? AOType
    {
        get => Get<object?>("AOType")!;
        set => Set("AOType", value);
    }
    public object? Power
    {
        get => Get<object?>("Power")!;
        set => Set("Power", value);
    }
    public object? Radius
    {
        get => Get<object?>("Radius")!;
        set => Set("Radius", value);
    }
}

public partial class SSGIEffect : LightingEffect
{
    protected internal SSGIEffect(Handle handle) : base(handle) { }
    public SSGIEffect() : base(Create("SSGIEffect")) { }
    public SSGIEffect(Instance? parent) : base(Create("SSGIEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect_
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class ScatterModel : Model
{
    protected internal ScatterModel(Handle handle) : base(handle) { }
    public ScatterModel() : base(Create("ScatterModel")) { }
    public ScatterModel(Instance? parent) : base(Create("ScatterModel")) => Parent = parent!;
    public bool AlignToSlope
    {
        get => Get<bool>("AlignToSlope")!;
        set => Set("AlignToSlope", value);
    }
    public double Clumping
    {
        get => Get<double>("Clumping")!;
        set => Set("Clumping", value);
    }
    public double CollisionDistance
    {
        get => Get<double>("CollisionDistance")!;
        set => Set("CollisionDistance", value);
    }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double FarDistance
    {
        get => Get<double>("FarDistance")!;
        set => Set("FarDistance", value);
    }
    public double InstanceCount
    {
        get => Get<double>("InstanceCount")!;
        set => Set("InstanceCount", value);
    }
    public double MaxHeight
    {
        get => Get<double>("MaxHeight")!;
        set => Set("MaxHeight", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaxSlope
    {
        get => Get<double>("MaxSlope")!;
        set => Set("MaxSlope", value);
    }
    public double MinHeight
    {
        get => Get<double>("MinHeight")!;
        set => Set("MinHeight", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public bool OnTerrain
    {
        get => Get<bool>("OnTerrain")!;
        set => Set("OnTerrain", value);
    }
    public string PlacementData
    {
        get => Get<string>("PlacementData")!;
        set => Set("PlacementData", value);
    }
    public double RenderDistance
    {
        get => Get<double>("RenderDistance")!;
        set => Set("RenderDistance", value);
    }
    public double Seed
    {
        get => Get<double>("Seed")!;
        set => Set("Seed", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public bool ShowTemplates
    {
        get => Get<bool>("ShowTemplates")!;
        set => Set("ShowTemplates", value);
    }
    public double Sink
    {
        get => Get<double>("Sink")!;
        set => Set("Sink", value);
    }
    public string Surfaces
    {
        get => Get<string>("Surfaces")!;
        set => Set("Surfaces", value);
    }
    public object? AddInstance() => Call<object?>("AddInstance", [])!;
    public object? AddInstances(params object?[] arguments) => Call<object?>("AddInstances", arguments)!;
    public object? ClearInstances() => Call<object?>("ClearInstances", [])!;
    public object? FindInstances(Vector3 center) => Call<object?>("FindInstances", [center])!;
    public object? GetInstance() => Call<object?>("GetInstance", [])!;
    public object? RemoveInstance() => Call<object?>("RemoveInstance", [])!;
    public object? RemoveInstances(Vector3 center) => Call<object?>("RemoveInstances", [center])!;
    public object? SetInstance() => Call<object?>("SetInstance", [])!;
}

public partial class SceneService : Service
{
    protected internal SceneService(Handle handle) : base(handle) { }
    public string ActiveScene
    {
        get => Get<string>("ActiveScene")!;
        set => Set("ActiveScene", value);
    }
    public string ActiveSceneId
    {
        get => Get<string>("ActiveSceneId")!;
        set => Set("ActiveSceneId", value);
    }
    public string CurrentScene
    {
        get => Get<string>("CurrentScene")!;
        set => Set("CurrentScene", value);
    }
    public double Revision
    {
        get => Get<double>("Revision")!;
        set => Set("Revision", value);
    }
    public string StartScene
    {
        get => Get<string>("StartScene")!;
        set => Set("StartScene", value);
    }
    public string StartSceneId
    {
        get => Get<string>("StartSceneId")!;
        set => Set("StartSceneId", value);
    }
    public object? CreateScene(string arg1) => Call<object?>("CreateScene", [arg1])!;
    public object? DeleteScene(string arg1) => Call<object?>("DeleteScene", [arg1])!;
    public object? DuplicateScene(string arg1, string arg2) => Call<object?>("DuplicateScene", [arg1, arg2])!;
    public object? GetSceneId(string? arg1 = null) => Call<object?>("GetSceneId", [arg1])!;
    public object? GetScenes() => Call<object?>("GetScenes", [])!;
    public object? HasScene(string arg1) => Call<object?>("HasScene", [arg1])!;
    public object? OpenScene(string arg1) => Call<object?>("OpenScene", [arg1])!;
    public object? RenameScene(string arg1, string arg2) => Call<object?>("RenameScene", [arg1, arg2])!;
    public object? SetStartScene(string arg1) => Call<object?>("SetStartScene", [arg1])!;
}

public partial class ScreenGui : LayerCollector
{
    protected internal ScreenGui(Handle handle) : base(handle) { }
    public ScreenGui() : base(Create("ScreenGui")) { }
    public ScreenGui(Instance? parent) : base(Create("ScreenGui")) => Parent = parent!;
    public Vector2 AbsolutePosition
    {
        get => Get<Vector2>("AbsolutePosition")!;
        set => Set("AbsolutePosition", value);
    }
    public Vector2 AbsoluteSize
    {
        get => Get<Vector2>("AbsoluteSize")!;
        set => Set("AbsoluteSize", value);
    }
    public bool AutoLocalize
    {
        get => Get<bool>("AutoLocalize")!;
        set => Set("AutoLocalize", value);
    }
    public bool ClipToDeviceSafeArea
    {
        get => Get<bool>("ClipToDeviceSafeArea")!;
        set => Set("ClipToDeviceSafeArea", value);
    }
    public double DisplayOrder
    {
        get => Get<double>("DisplayOrder")!;
        set => Set("DisplayOrder", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool IgnoreCursorInset
    {
        get => Get<bool>("IgnoreCursorInset")!;
        set => Set("IgnoreCursorInset", value);
    }
    public bool IgnoreGuiInset
    {
        get => Get<bool>("IgnoreGuiInset")!;
        set => Set("IgnoreGuiInset", value);
    }
    public Enum.RolloutState InputSinkEnabled
    {
        get => Get<Enum.RolloutState>("InputSinkEnabled")!;
        set => Set("InputSinkEnabled", value);
    }
    public Vector2 RenderOffset
    {
        get => Get<Vector2>("RenderOffset")!;
        set => Set("RenderOffset", value);
    }
    public bool RenderOnTop
    {
        get => Get<bool>("RenderOnTop")!;
        set => Set("RenderOnTop", value);
    }
    public bool ResetOnSpawn
    {
        get => Get<bool>("ResetOnSpawn")!;
        set => Set("ResetOnSpawn", value);
    }
    public object? SafeAreaCompatibility
    {
        get => Get<object?>("SafeAreaCompatibility")!;
        set => Set("SafeAreaCompatibility", value);
    }
    public object? ScreenInsets
    {
        get => Get<object?>("ScreenInsets")!;
        set => Set("ScreenInsets", value);
    }
    public object? SelectionBehavior
    {
        get => Get<object?>("SelectionBehavior")!;
        set => Set("SelectionBehavior", value);
    }
    public bool SelectionGroup
    {
        get => Get<bool>("SelectionGroup")!;
        set => Set("SelectionGroup", value);
    }
    public Vector2 Size
    {
        get => Get<Vector2>("Size")!;
        set => Set("Size", value);
    }
    public object? ZIndexBehavior
    {
        get => Get<object?>("ZIndexBehavior")!;
        set => Set("ZIndexBehavior", value);
    }
}

public partial class ScreenSpaceCavityEffect : LightingEffect
{
    protected internal ScreenSpaceCavityEffect(Handle handle) : base(handle) { }
    public ScreenSpaceCavityEffect() : base(Create("ScreenSpaceCavityEffect")) { }
    public ScreenSpaceCavityEffect(Instance? parent) : base(Create("ScreenSpaceCavityEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class ScreenSpaceConeTracingEffect : LightingEffect
{
    protected internal ScreenSpaceConeTracingEffect(Handle handle) : base(handle) { }
    public ScreenSpaceConeTracingEffect() : base(Create("ScreenSpaceConeTracingEffect")) { }
    public ScreenSpaceConeTracingEffect(Instance? parent) : base(Create("ScreenSpaceConeTracingEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect_
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class ScreenSpaceOutlineEffect : LightingEffect
{
    protected internal ScreenSpaceOutlineEffect(Handle handle) : base(handle) { }
    public ScreenSpaceOutlineEffect() : base(Create("ScreenSpaceOutlineEffect")) { }
    public ScreenSpaceOutlineEffect(Instance? parent) : base(Create("ScreenSpaceOutlineEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class ScreenSpaceReflectionsEffect : LightingEffect
{
    protected internal ScreenSpaceReflectionsEffect(Handle handle) : base(handle) { }
    public ScreenSpaceReflectionsEffect() : base(Create("ScreenSpaceReflectionsEffect")) { }
    public ScreenSpaceReflectionsEffect(Instance? parent) : base(Create("ScreenSpaceReflectionsEffect")) => Parent = parent!;
}

public partial class Script : BaseScript
{
    protected internal Script(Handle handle) : base(handle) { }
    public Script() : base(Create("Script")) { }
    public Script(Instance? parent) : base(Create("Script")) => Parent = parent!;
    public bool Disabled
    {
        get => Get<bool>("Disabled")!;
        set => Set("Disabled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string Language
    {
        get => Get<string>("Language")!;
        set => Set("Language", value);
    }
    public object? RunContext
    {
        get => Get<object?>("RunContext")!;
        set => Set("RunContext", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
}

public partial class ScriptContext : Service
{
    protected internal ScriptContext(Handle handle) : base(handle) { }
    public bool DebuggerEnabled
    {
        get => Get<bool>("DebuggerEnabled")!;
        set => Set("DebuggerEnabled", value);
    }
    public bool IsSingleplayer
    {
        get => Get<bool>("IsSingleplayer")!;
        set => Set("IsSingleplayer", value);
    }
    public object? SingleplayerScriptMode
    {
        get => Get<object?>("SingleplayerScriptMode")!;
        set => Set("SingleplayerScriptMode", value);
    }
    public object? DebugEnable(params object?[] arguments) => Call<object?>("DebugEnable", arguments)!;
    public object? DebugGetBreakpoints(params object?[] arguments) => Call<object?>("DebugGetBreakpoints", arguments)!;
    public object? DebugGetFrames(params object?[] arguments) => Call<object?>("DebugGetFrames", arguments)!;
    public object? DebugGetLocals(params object?[] arguments) => Call<object?>("DebugGetLocals", arguments)!;
    public object? DebugGetPausedThreads(params object?[] arguments) => Call<object?>("DebugGetPausedThreads", arguments)!;
    public object? DebugPause(params object?[] arguments) => Call<object?>("DebugPause", arguments)!;
    public object? DebugRemotePoll(params object?[] arguments) => Call<object?>("DebugRemotePoll", arguments)!;
    public object? DebugRemoteSend(params object?[] arguments) => Call<object?>("DebugRemoteSend", arguments)!;
    public object? DebugResume(params object?[] arguments) => Call<object?>("DebugResume", arguments)!;
    public object? DebugSetBreakpoint(params object?[] arguments) => Call<object?>("DebugSetBreakpoint", arguments)!;
    public object? Run(string arg1, string arg2) => Call<object?>("Run", [arg1, arg2])!;
}

public partial class ScriptEditorService : Service
{
    protected internal ScriptEditorService(Handle handle) : base(handle) { }
    public object? GetEditorSource(params object?[] arguments) => Call<object?>("GetEditorSource", arguments)!;
    public Task<object?> UpdateSourceAsync(params object?[] arguments) => CallAsync<object?>("UpdateSourceAsync", arguments);
}

public partial class ScrollingFrame : GuiObject
{
    protected internal ScrollingFrame(Handle handle) : base(handle) { }
    public ScrollingFrame() : base(Create("ScrollingFrame")) { }
    public ScrollingFrame(Instance? parent) : base(Create("ScrollingFrame")) => Parent = parent!;
    public Vector2 AbsoluteCanvasSize
    {
        get => Get<Vector2>("AbsoluteCanvasSize")!;
        set => Set("AbsoluteCanvasSize", value);
    }
    public Vector2 AbsoluteWindowSize
    {
        get => Get<Vector2>("AbsoluteWindowSize")!;
        set => Set("AbsoluteWindowSize", value);
    }
    public object? AutomaticCanvasSize
    {
        get => Get<object?>("AutomaticCanvasSize")!;
        set => Set("AutomaticCanvasSize", value);
    }
    public string BottomImage
    {
        get => Get<string>("BottomImage")!;
        set => Set("BottomImage", value);
    }
    public Vector2 CanvasPosition
    {
        get => Get<Vector2>("CanvasPosition")!;
        set => Set("CanvasPosition", value);
    }
    public UDim2 CanvasSize
    {
        get => Get<UDim2>("CanvasSize")!;
        set => Set("CanvasSize", value);
    }
    public object? ElasticBehavior
    {
        get => Get<object?>("ElasticBehavior")!;
        set => Set("ElasticBehavior", value);
    }
    public object? HorizontalScrollBarInset
    {
        get => Get<object?>("HorizontalScrollBarInset")!;
        set => Set("HorizontalScrollBarInset", value);
    }
    public string MidImage
    {
        get => Get<string>("MidImage")!;
        set => Set("MidImage", value);
    }
    public bool ScrollBarAutoHide
    {
        get => Get<bool>("ScrollBarAutoHide")!;
        set => Set("ScrollBarAutoHide", value);
    }
    public double ScrollBarFadeDelay
    {
        get => Get<double>("ScrollBarFadeDelay")!;
        set => Set("ScrollBarFadeDelay", value);
    }
    public double ScrollBarFadeSpeed
    {
        get => Get<double>("ScrollBarFadeSpeed")!;
        set => Set("ScrollBarFadeSpeed", value);
    }
    public Color3 ScrollBarImageColor3
    {
        get => Get<Color3>("ScrollBarImageColor3")!;
        set => Set("ScrollBarImageColor3", value);
    }
    public double ScrollBarImageTransparency
    {
        get => Get<double>("ScrollBarImageTransparency")!;
        set => Set("ScrollBarImageTransparency", value);
    }
    public double ScrollBarMinimumHandleSize
    {
        get => Get<double>("ScrollBarMinimumHandleSize")!;
        set => Set("ScrollBarMinimumHandleSize", value);
    }
    public double ScrollBarThickness
    {
        get => Get<double>("ScrollBarThickness")!;
        set => Set("ScrollBarThickness", value);
    }
    public double ScrollSmoothness
    {
        get => Get<double>("ScrollSmoothness")!;
        set => Set("ScrollSmoothness", value);
    }
    public double ScrollSpeed
    {
        get => Get<double>("ScrollSpeed")!;
        set => Set("ScrollSpeed", value);
    }
    public object? ScrollingDirection
    {
        get => Get<object?>("ScrollingDirection")!;
        set => Set("ScrollingDirection", value);
    }
    public bool ScrollingEnabled
    {
        get => Get<bool>("ScrollingEnabled")!;
        set => Set("ScrollingEnabled", value);
    }
    public bool SmoothScrollingEnabled
    {
        get => Get<bool>("SmoothScrollingEnabled")!;
        set => Set("SmoothScrollingEnabled", value);
    }
    public string TopImage
    {
        get => Get<string>("TopImage")!;
        set => Set("TopImage", value);
    }
    public object? VerticalScrollBarInset
    {
        get => Get<object?>("VerticalScrollBarInset")!;
        set => Set("VerticalScrollBarInset", value);
    }
    public bool VirtualizedScrolling
    {
        get => Get<bool>("VirtualizedScrolling")!;
        set => Set("VirtualizedScrolling", value);
    }
    public object? GetScrollVelocity() => Call<object?>("GetScrollVelocity", [])!;
    public object? ResetScrollVelocity() => Call<object?>("ResetScrollVelocity", [])!;
}

public partial class Seat : Part
{
    protected internal Seat(Handle handle) : base(handle) { }
    public Seat() : base(Create("Seat")) { }
    public Seat(Instance? parent) : base(Create("Seat")) => Parent = parent!;
    public object? Occupant
    {
        get => Get<object?>("Occupant")!;
        set => Set("Occupant", value);
    }
    public object? Sit(params object?[] arguments) => Call<object?>("Sit", arguments)!;
}

public partial class Selection : Service
{
    protected internal Selection(Handle handle) : base(handle) { }
    public double SelectionThickness
    {
        get => Get<double>("SelectionThickness")!;
        set => Set("SelectionThickness", value);
    }
    public Signal SelectionChanged
    {
        get => Get<Signal>("SelectionChanged")!;
    }
    public object? Add() => Call<object?>("Add", [])!;
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? Get_() => Call<object?>("Get", [])!;
    public object? Remove() => Call<object?>("Remove", [])!;
    public object? Set_() => Call<object?>("Set", [])!;
}

public partial class SelectionBox : Highlight
{
    protected internal SelectionBox(Handle handle) : base(handle) { }
    public SelectionBox() : base(Create("SelectionBox")) { }
    public SelectionBox(Instance? parent) : base(Create("SelectionBox")) => Parent = parent!;
    public BrickColor Color
    {
        get => Get<BrickColor>("Color")!;
        set => Set("Color", value);
    }
    public object? Color3
    {
        get => Get<object?>("Color3")!;
        set => Set("Color3", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double LineThickness
    {
        get => Get<double>("LineThickness")!;
        set => Set("LineThickness", value);
    }
    public object? SurfaceColor3
    {
        get => Get<object?>("SurfaceColor3")!;
        set => Set("SurfaceColor3", value);
    }
    public object? SurfaceTransparency
    {
        get => Get<object?>("SurfaceTransparency")!;
        set => Set("SurfaceTransparency", value);
    }
    public object? Transparency
    {
        get => Get<object?>("Transparency")!;
        set => Set("Transparency", value);
    }
    public object? Visible
    {
        get => Get<object?>("Visible")!;
        set => Set("Visible", value);
    }
}

public partial class SerializationService : Service
{
    protected internal SerializationService(Handle handle) : base(handle) { }
    public Task<object?> DeserializeInstancesAsync(byte[] arg1, bool? fresh_unique_ids = null) => CallAsync<object?>("DeserializeInstancesAsync", [arg1, fresh_unique_ids]);
    public Task<object?> SerializeInstancesAsync() => CallAsync<object?>("SerializeInstancesAsync", []);
}

public partial class ServerScriptService : Service
{
    protected internal ServerScriptService(Handle handle) : base(handle) { }
    public bool LoadStringEnabled
    {
        get => Get<bool>("LoadStringEnabled")!;
        set => Set("LoadStringEnabled", value);
    }
}

public partial class ServerStorage : Service
{
    protected internal ServerStorage(Handle handle) : base(handle) { }
}

public partial class Shape2D : WorldObject2D
{
    protected internal Shape2D(Handle handle) : base(handle) { }
    public Shape2D() : base(Create("Shape2D")) { }
    public Shape2D(Instance? parent) : base(Create("Shape2D")) => Parent = parent!;
    public bool Closed
    {
        get => Get<bool>("Closed")!;
        set => Set("Closed", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public Vector2 Points
    {
        get => Get<Vector2>("Points")!;
        set => Set("Points", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
}

public partial class SharedStorage : Service
{
    protected internal SharedStorage(Handle handle) : base(handle) { }
}

public partial class SharedTableRegistry : Service
{
    protected internal SharedTableRegistry(Handle handle) : base(handle) { }
    public object? GetSharedTable(string name) => Call<object?>("GetSharedTable", [name])!;
    public object? SetSharedTable(string name, object? replacement = null) => Call<object?>("SetSharedTable", [name, replacement])!;
}

public partial class Sky : Instance
{
    protected internal Sky(Handle handle) : base(handle) { }
    public Sky() : base(Create("Sky")) { }
    public Sky(Instance? parent) : base(Create("Sky")) => Parent = parent!;
    public bool CelestialBodiesShown
    {
        get => Get<bool>("CelestialBodiesShown")!;
        set => Set("CelestialBodiesShown", value);
    }
    public double MoonAngularSize
    {
        get => Get<double>("MoonAngularSize")!;
        set => Set("MoonAngularSize", value);
    }
    public object? MoonTextureId
    {
        get => Get<object?>("MoonTextureId")!;
        set => Set("MoonTextureId", value);
    }
    public object? SkyboxBk
    {
        get => Get<object?>("SkyboxBk")!;
        set => Set("SkyboxBk", value);
    }
    public object? SkyboxDn
    {
        get => Get<object?>("SkyboxDn")!;
        set => Set("SkyboxDn", value);
    }
    public object? SkyboxFt
    {
        get => Get<object?>("SkyboxFt")!;
        set => Set("SkyboxFt", value);
    }
    public object? SkyboxLf
    {
        get => Get<object?>("SkyboxLf")!;
        set => Set("SkyboxLf", value);
    }
    public Vector3 SkyboxOrientation
    {
        get => Get<Vector3>("SkyboxOrientation")!;
        set => Set("SkyboxOrientation", value);
    }
    public object? SkyboxRt
    {
        get => Get<object?>("SkyboxRt")!;
        set => Set("SkyboxRt", value);
    }
    public object? SkyboxUp
    {
        get => Get<object?>("SkyboxUp")!;
        set => Set("SkyboxUp", value);
    }
    public double StarCount
    {
        get => Get<double>("StarCount")!;
        set => Set("StarCount", value);
    }
    public double SunAngularSize
    {
        get => Get<double>("SunAngularSize")!;
        set => Set("SunAngularSize", value);
    }
    public object? SunTextureId
    {
        get => Get<object?>("SunTextureId")!;
        set => Set("SunTextureId", value);
    }
}

public partial class SkyLightEffect : LightingEffect
{
    protected internal SkyLightEffect(Handle handle) : base(handle) { }
    public SkyLightEffect() : base(Create("SkyLightEffect")) { }
    public SkyLightEffect(Instance? parent) : base(Create("SkyLightEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class SoftBody : Instance
{
    protected internal SoftBody(Handle handle) : base(handle) { }
    public SoftBody() : base(Create("SoftBody")) { }
    public SoftBody(Instance? parent) : base(Create("SoftBody")) => Parent = parent!;
    public bool Anchored
    {
        get => Get<bool>("Anchored")!;
        set => Set("Anchored", value);
    }
    public object? BendCompliance
    {
        get => Get<object?>("BendCompliance")!;
        set => Set("BendCompliance", value);
    }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public object? Damping
    {
        get => Get<object?>("Damping")!;
        set => Set("Damping", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Friction
    {
        get => Get<object?>("Friction")!;
        set => Set("Friction", value);
    }
    public object? GravityScale
    {
        get => Get<object?>("GravityScale")!;
        set => Set("GravityScale", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public object? Mass
    {
        get => Get<object?>("Mass")!;
        set => Set("Mass", value);
    }
    public object? Material
    {
        get => Get<object?>("Material")!;
        set => Set("Material", value);
    }
    public string MaterialVariant
    {
        get => Get<string>("MaterialVariant")!;
        set => Set("MaterialVariant", value);
    }
    public object? MeshContent
    {
        get => Get<object?>("MeshContent")!;
        set => Set("MeshContent", value);
    }
    public string MeshId
    {
        get => Get<string>("MeshId")!;
        set => Set("MeshId", value);
    }
    public double MeshIndex
    {
        get => Get<double>("MeshIndex")!;
        set => Set("MeshIndex", value);
    }
    public object? Pressure
    {
        get => Get<object?>("Pressure")!;
        set => Set("Pressure", value);
    }
    public Vector3 Scale
    {
        get => Get<Vector3>("Scale")!;
        set => Set("Scale", value);
    }
    public object? ShapeRetention
    {
        get => Get<object?>("ShapeRetention")!;
        set => Set("ShapeRetention", value);
    }
    public double SolverIterations
    {
        get => Get<double>("SolverIterations")!;
        set => Set("SolverIterations", value);
    }
    public object? SpringCompliance
    {
        get => Get<object?>("SpringCompliance")!;
        set => Set("SpringCompliance", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public object? VertexRadius
    {
        get => Get<object?>("VertexRadius")!;
        set => Set("VertexRadius", value);
    }
    public Signal Touched
    {
        get => Get<Signal>("Touched")!;
    }
    public object? ApplyImpulse(params object?[] arguments) => Call<object?>("ApplyImpulse", arguments)!;
    public object? GetSimulationCFrame(params object?[] arguments) => Call<object?>("GetSimulationCFrame", arguments)!;
}

public partial class Sound : Instance
{
    protected internal Sound(Handle handle) : base(handle) { }
    public Sound() : base(Create("Sound")) { }
    public Sound(Instance? parent) : base(Create("Sound")) => Parent = parent!;
    public object? AudioContent
    {
        get => Get<object?>("AudioContent")!;
        set => Set("AudioContent", value);
    }
    public object? EditableSound
    {
        get => Get<object?>("EditableSound")!;
        set => Set("EditableSound", value);
    }
    public bool IsLoaded
    {
        get => Get<bool>("IsLoaded")!;
        set => Set("IsLoaded", value);
    }
    public bool IsPaused
    {
        get => Get<bool>("IsPaused")!;
        set => Set("IsPaused", value);
    }
    public bool IsPlaying
    {
        get => Get<bool>("IsPlaying")!;
        set => Set("IsPlaying", value);
    }
    public NumberRange LoopRegion
    {
        get => Get<NumberRange>("LoopRegion")!;
        set => Set("LoopRegion", value);
    }
    public bool Looped
    {
        get => Get<bool>("Looped")!;
        set => Set("Looped", value);
    }
    public bool PlayOnRemove
    {
        get => Get<bool>("PlayOnRemove")!;
        set => Set("PlayOnRemove", value);
    }
    public double PlaybackLoudness
    {
        get => Get<double>("PlaybackLoudness")!;
        set => Set("PlaybackLoudness", value);
    }
    public NumberRange PlaybackRegion
    {
        get => Get<NumberRange>("PlaybackRegion")!;
        set => Set("PlaybackRegion", value);
    }
    public bool PlaybackRegionsEnabled
    {
        get => Get<bool>("PlaybackRegionsEnabled")!;
        set => Set("PlaybackRegionsEnabled", value);
    }
    public double PlaybackSpeed
    {
        get => Get<double>("PlaybackSpeed")!;
        set => Set("PlaybackSpeed", value);
    }
    public bool Playing
    {
        get => Get<bool>("Playing")!;
        set => Set("Playing", value);
    }
    public double RollOffMaxDistance
    {
        get => Get<double>("RollOffMaxDistance")!;
        set => Set("RollOffMaxDistance", value);
    }
    public double RollOffMinDistance
    {
        get => Get<double>("RollOffMinDistance")!;
        set => Set("RollOffMinDistance", value);
    }
    public object? RollOffMode
    {
        get => Get<object?>("RollOffMode")!;
        set => Set("RollOffMode", value);
    }
    public object? SoundGroup
    {
        get => Get<object?>("SoundGroup")!;
        set => Set("SoundGroup", value);
    }
    public string SoundId
    {
        get => Get<string>("SoundId")!;
        set => Set("SoundId", value);
    }
    public double TimeLength
    {
        get => Get<double>("TimeLength")!;
        set => Set("TimeLength", value);
    }
    public double TimePosition
    {
        get => Get<double>("TimePosition")!;
        set => Set("TimePosition", value);
    }
    public double Volume
    {
        get => Get<double>("Volume")!;
        set => Set("Volume", value);
    }
    public Signal DidLoop
    {
        get => Get<Signal>("DidLoop")!;
    }
    public Signal Ended
    {
        get => Get<Signal>("Ended")!;
    }
    public Signal Loaded
    {
        get => Get<Signal>("Loaded")!;
    }
    public Signal Paused
    {
        get => Get<Signal>("Paused")!;
    }
    public Signal Played
    {
        get => Get<Signal>("Played")!;
    }
    public Signal Resumed
    {
        get => Get<Signal>("Resumed")!;
    }
    public Signal Stopped
    {
        get => Get<Signal>("Stopped")!;
    }
    public object? Pause() => Call<object?>("Pause", [])!;
    public object? Play() => Call<object?>("Play", [])!;
    public object? Resume() => Call<object?>("Resume", [])!;
    public object? Stop() => Call<object?>("Stop", [])!;
}

public partial class SoundGroup : Instance
{
    protected internal SoundGroup(Handle handle) : base(handle) { }
    public SoundGroup() : base(Create("SoundGroup")) { }
    public SoundGroup(Instance? parent) : base(Create("SoundGroup")) => Parent = parent!;
}

public partial class SoundService : Service
{
    protected internal SoundService(Handle handle) : base(handle) { }
    public bool AcousticSimulationEnabled
    {
        get => Get<bool>("AcousticSimulationEnabled")!;
        set => Set("AcousticSimulationEnabled", value);
    }
    public object? AmbientReverb
    {
        get => Get<object?>("AmbientReverb")!;
        set => Set("AmbientReverb", value);
    }
    public Enum.RolloutState AudioApiByDefault
    {
        get => Get<Enum.RolloutState>("AudioApiByDefault")!;
        set => Set("AudioApiByDefault", value);
    }
    public Enum.RolloutState CharacterSoundsUseNewApi
    {
        get => Get<Enum.RolloutState>("CharacterSoundsUseNewApi")!;
        set => Set("CharacterSoundsUseNewApi", value);
    }
    public Enum.ListenerLocation DefaultListenerLocation
    {
        get => Get<Enum.ListenerLocation>("DefaultListenerLocation")!;
        set => Set("DefaultListenerLocation", value);
    }
    public bool DiffractionEnabled
    {
        get => Get<bool>("DiffractionEnabled")!;
        set => Set("DiffractionEnabled", value);
    }
    public double DistanceFactor
    {
        get => Get<double>("DistanceFactor")!;
        set => Set("DistanceFactor", value);
    }
    public double DopplerScale
    {
        get => Get<double>("DopplerScale")!;
        set => Set("DopplerScale", value);
    }
    public bool IsNewExpForAudioApiByDefault
    {
        get => Get<bool>("IsNewExpForAudioApiByDefault")!;
        set => Set("IsNewExpForAudioApiByDefault", value);
    }
    public CFrame ListenerCFrame
    {
        get => Get<CFrame>("ListenerCFrame")!;
        set => Set("ListenerCFrame", value);
    }
    public Enum.ListenerType ListenerType
    {
        get => Get<Enum.ListenerType>("ListenerType")!;
        set => Set("ListenerType", value);
    }
    public bool OcclusionEnabled
    {
        get => Get<bool>("OcclusionEnabled")!;
        set => Set("OcclusionEnabled", value);
    }
    public bool RespectFilteringEnabled
    {
        get => Get<bool>("RespectFilteringEnabled")!;
        set => Set("RespectFilteringEnabled", value);
    }
    public bool ReverbEnabled
    {
        get => Get<bool>("ReverbEnabled")!;
        set => Set("ReverbEnabled", value);
    }
    public double RolloffScale
    {
        get => Get<double>("RolloffScale")!;
        set => Set("RolloffScale", value);
    }
    public Enum.VolumetricAudio VolumetricAudio
    {
        get => Get<Enum.VolumetricAudio>("VolumetricAudio")!;
        set => Set("VolumetricAudio", value);
    }
    public object? GetListener() => Call<object?>("GetListener", [])!;
    public object? PlayLocalSound() => Call<object?>("PlayLocalSound", [])!;
    public object? SetListener(Enum.ListenerType item, CFrame cframe) => Call<object?>("SetListener", [item, cframe])!;
}

public partial class SpaceService : Service
{
    protected internal SpaceService(Handle handle) : base(handle) { }
    public object? DeleteSpaceEmoji(object? arg1, string arg2, string arg3) => Call<object?>("DeleteSpaceEmoji", [arg1, arg2, arg3])!;
    public object? GetService(params object?[] arguments) => Call<object?>("GetService", arguments)!;
    public object? GetSpaceProfile(object? arg1, string arg2) => Call<object?>("GetSpaceProfile", [arg1, arg2])!;
    public object? ListSpaceEmojis(object? arg1, string arg2) => Call<object?>("ListSpaceEmojis", [arg1, arg2])!;
    public object? ListSpaces() => Call<object?>("ListSpaces", [])!;
    public object? UpdateSpaceProfile(object? arg1, string arg2) => Call<object?>("UpdateSpaceProfile", [arg1, arg2])!;
    public object? UploadSpaceAvatar(object? arg1, string arg2) => Call<object?>("UploadSpaceAvatar", [arg1, arg2])!;
    public object? UploadSpaceBanner(object? arg1, string arg2) => Call<object?>("UploadSpaceBanner", [arg1, arg2])!;
    public object? UploadSpaceEmoji(object? arg1, string room_id, string shortcode, string contents) => Call<object?>("UploadSpaceEmoji", [arg1, room_id, shortcode, contents])!;
}

public partial class SpawnLocation : Part
{
    protected internal SpawnLocation(Handle handle) : base(handle) { }
    public SpawnLocation() : base(Create("SpawnLocation")) { }
    public SpawnLocation(Instance? parent) : base(Create("SpawnLocation")) => Parent = parent!;
    public double Duration
    {
        get => Get<double>("Duration")!;
        set => Set("Duration", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool Neutral
    {
        get => Get<bool>("Neutral")!;
        set => Set("Neutral", value);
    }
}

public partial class SpecialMesh : Instance
{
    protected internal SpecialMesh(Handle handle) : base(handle) { }
    public SpecialMesh() : base(Create("SpecialMesh")) { }
    public SpecialMesh(Instance? parent) : base(Create("SpecialMesh")) => Parent = parent!;
    public string MeshId
    {
        get => Get<string>("MeshId")!;
        set => Set("MeshId", value);
    }
    public object? MeshType
    {
        get => Get<object?>("MeshType")!;
        set => Set("MeshType", value);
    }
    public Vector3 Offset
    {
        get => Get<Vector3>("Offset")!;
        set => Set("Offset", value);
    }
    public Vector3 Scale
    {
        get => Get<Vector3>("Scale")!;
        set => Set("Scale", value);
    }
    public string TextureId
    {
        get => Get<string>("TextureId")!;
        set => Set("TextureId", value);
    }
    public Vector3 VertexColor
    {
        get => Get<Vector3>("VertexColor")!;
        set => Set("VertexColor", value);
    }
}

public partial class SphereHandleAdornment : ValueBase
{
    protected internal SphereHandleAdornment(Handle handle) : base(handle) { }
    public SphereHandleAdornment() : base(Create("SphereHandleAdornment")) { }
    public SphereHandleAdornment(Instance? parent) : base(Create("SphereHandleAdornment")) => Parent = parent!;
    public Enum.AdornCullingMode AdornCullingMode
    {
        get => Get<Enum.AdornCullingMode>("AdornCullingMode")!;
        set => Set("AdornCullingMode", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public Enum.AdornShading Shading
    {
        get => Get<Enum.AdornShading>("Shading")!;
        set => Set("Shading", value);
    }
}

public partial class SplineValue : ValueBase
{
    protected internal SplineValue(Handle handle) : base(handle) { }
    public SplineValue() : base(Create("SplineValue")) { }
    public SplineValue(Instance? parent) : base(Create("SplineValue")) => Parent = parent!;
    public object? Value
    {
        get => Get<object?>("Value")!;
        set => Set("Value", value);
    }
}

public partial class SpotLight : Light
{
    protected internal SpotLight(Handle handle) : base(handle) { }
    public SpotLight() : base(Create("SpotLight")) { }
    public SpotLight(Instance? parent) : base(Create("SpotLight")) => Parent = parent!;
    public double Angle
    {
        get => Get<double>("Angle")!;
        set => Set("Angle", value);
    }
    public new object? Brightness
    {
        get => Get<object?>("Brightness")!;
        set => Set("Brightness", value);
    }
    public new object? Color
    {
        get => Get<object?>("Color")!;
        set => Set("Color", value);
    }
    public new object? Cookie
    {
        get => Get<object?>("Cookie")!;
        set => Set("Cookie", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Face
    {
        get => Get<object?>("Face")!;
        set => Set("Face", value);
    }
    public new object? IESProfile
    {
        get => Get<object?>("IESProfile")!;
        set => Set("IESProfile", value);
    }
    public new object? LastError
    {
        get => Get<object?>("LastError")!;
        set => Set("LastError", value);
    }
    public double Range
    {
        get => Get<double>("Range")!;
        set => Set("Range", value);
    }
    public new object? Shadows
    {
        get => Get<object?>("Shadows")!;
        set => Set("Shadows", value);
    }
}

public partial class SpringConstraint : Constraint
{
    protected internal SpringConstraint(Handle handle) : base(handle) { }
    public SpringConstraint() : base(Create("SpringConstraint")) { }
    public SpringConstraint(Instance? parent) : base(Create("SpringConstraint")) => Parent = parent!;
    public double Coils
    {
        get => Get<double>("Coils")!;
        set => Set("Coils", value);
    }
    public BrickColor Color
    {
        get => Get<BrickColor>("Color")!;
        set => Set("Color", value);
    }
    public double CurrentLength
    {
        get => Get<double>("CurrentLength")!;
        set => Set("CurrentLength", value);
    }
    public object? Damping
    {
        get => Get<object?>("Damping")!;
        set => Set("Damping", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? FreeLength
    {
        get => Get<object?>("FreeLength")!;
        set => Set("FreeLength", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public object? MaxForce
    {
        get => Get<object?>("MaxForce")!;
        set => Set("MaxForce", value);
    }
    public object? MaxLength
    {
        get => Get<object?>("MaxLength")!;
        set => Set("MaxLength", value);
    }
    public object? MinLength
    {
        get => Get<object?>("MinLength")!;
        set => Set("MinLength", value);
    }
    public object? Radius
    {
        get => Get<object?>("Radius")!;
        set => Set("Radius", value);
    }
    public bool Stand
    {
        get => Get<bool>("Stand")!;
        set => Set("Stand", value);
    }
    public object? Stiffness
    {
        get => Get<object?>("Stiffness")!;
        set => Set("Stiffness", value);
    }
    public object? Thickness
    {
        get => Get<object?>("Thickness")!;
        set => Set("Thickness", value);
    }
    public bool Visible
    {
        get => Get<bool>("Visible")!;
        set => Set("Visible", value);
    }
    public object? GetDebugAppliedForce(params object?[] arguments) => Call<object?>("GetDebugAppliedForce", arguments)!;
    public object? GetDebugAppliedTorque(params object?[] arguments) => Call<object?>("GetDebugAppliedTorque", arguments)!;
}

public partial class SpringConstraint2D : Constraint2D
{
    protected internal SpringConstraint2D(Handle handle) : base(handle) { }
    public SpringConstraint2D() : base(Create("SpringConstraint2D")) { }
    public SpringConstraint2D(Instance? parent) : base(Create("SpringConstraint2D")) => Parent = parent!;
}

public partial class Sprite2D : ImageLabel
{
    protected internal Sprite2D(Handle handle) : base(handle) { }
    public Sprite2D() : base(Create("Sprite2D")) { }
    public Sprite2D(Instance? parent) : base(Create("Sprite2D")) => Parent = parent!;
    public string DepthMap
    {
        get => Get<string>("DepthMap")!;
        set => Set("DepthMap", value);
    }
    public double DepthScale
    {
        get => Get<double>("DepthScale")!;
        set => Set("DepthScale", value);
    }
    public double Frame
    {
        get => Get<double>("Frame")!;
        set => Set("Frame", value);
    }
    public Vector2 FrameGrid
    {
        get => Get<Vector2>("FrameGrid")!;
        set => Set("FrameGrid", value);
    }
    public double FrameRate
    {
        get => Get<double>("FrameRate")!;
        set => Set("FrameRate", value);
    }
    public string HeightMap
    {
        get => Get<string>("HeightMap")!;
        set => Set("HeightMap", value);
    }
    public double HeightScale
    {
        get => Get<double>("HeightScale")!;
        set => Set("HeightScale", value);
    }
    public bool Looped
    {
        get => Get<bool>("Looped")!;
        set => Set("Looped", value);
    }
    public string NormalMap
    {
        get => Get<string>("NormalMap")!;
        set => Set("NormalMap", value);
    }
    public double NormalStrength
    {
        get => Get<double>("NormalStrength")!;
        set => Set("NormalStrength", value);
    }
    public bool Playing
    {
        get => Get<bool>("Playing")!;
        set => Set("Playing", value);
    }
    public object? Play() => Call<object?>("Play", [])!;
    public object? Stop() => Call<object?>("Stop", [])!;
}

public partial class StarterCharacterScripts : Instance
{
    protected internal StarterCharacterScripts(Handle handle) : base(handle) { }
}

public partial class StarterGear : Instance
{
    protected internal StarterGear(Handle handle) : base(handle) { }
}

public partial class StarterGui : Service
{
    protected internal StarterGui(Handle handle) : base(handle) { }
    public object? ClipsDescendantsSupportsRotation
    {
        get => Get<object?>("ClipsDescendantsSupportsRotation")!;
        set => Set("ClipsDescendantsSupportsRotation", value);
    }
    public bool ProcessUserInput
    {
        get => Get<bool>("ProcessUserInput")!;
        set => Set("ProcessUserInput", value);
    }
    public bool ResetPlayerGuiOnSpawn
    {
        get => Get<bool>("ResetPlayerGuiOnSpawn")!;
        set => Set("ResetPlayerGuiOnSpawn", value);
    }
    public object? RtlTextSupport
    {
        get => Get<object?>("RtlTextSupport")!;
        set => Set("RtlTextSupport", value);
    }
    public object? ScreenOrientation
    {
        get => Get<object?>("ScreenOrientation")!;
        set => Set("ScreenOrientation", value);
    }
    public bool ShowDevelopmentGui
    {
        get => Get<bool>("ShowDevelopmentGui")!;
        set => Set("ShowDevelopmentGui", value);
    }
    public object? VirtualCursorMode
    {
        get => Get<object?>("VirtualCursorMode")!;
        set => Set("VirtualCursorMode", value);
    }
}

public partial class StarterPack : Service
{
    protected internal StarterPack(Handle handle) : base(handle) { }
}

public partial class StarterPlayer : Service
{
    protected internal StarterPlayer(Handle handle) : base(handle) { }
    public bool AllowCustomAnimations
    {
        get => Get<bool>("AllowCustomAnimations")!;
        set => Set("AllowCustomAnimations", value);
    }
    public bool AutoJumpEnabled
    {
        get => Get<bool>("AutoJumpEnabled")!;
        set => Set("AutoJumpEnabled", value);
    }
    public Enum.RolloutState AvatarJointUpgrade_SerializedRollout
    {
        get => Get<Enum.RolloutState>("AvatarJointUpgrade_SerializedRollout")!;
        set => Set("AvatarJointUpgrade_SerializedRollout", value);
    }
    public double CameraMaxZoomDistance
    {
        get => Get<double>("CameraMaxZoomDistance")!;
        set => Set("CameraMaxZoomDistance", value);
    }
    public double CameraMinZoomDistance
    {
        get => Get<double>("CameraMinZoomDistance")!;
        set => Set("CameraMinZoomDistance", value);
    }
    public Enum.CameraMode CameraMode
    {
        get => Get<Enum.CameraMode>("CameraMode")!;
        set => Set("CameraMode", value);
    }
    public bool CharacterBreakJointsOnDeath
    {
        get => Get<bool>("CharacterBreakJointsOnDeath")!;
        set => Set("CharacterBreakJointsOnDeath", value);
    }
    public double CharacterJumpHeight
    {
        get => Get<double>("CharacterJumpHeight")!;
        set => Set("CharacterJumpHeight", value);
    }
    public double CharacterJumpPower
    {
        get => Get<double>("CharacterJumpPower")!;
        set => Set("CharacterJumpPower", value);
    }
    public double CharacterMaxSlopeAngle
    {
        get => Get<double>("CharacterMaxSlopeAngle")!;
        set => Set("CharacterMaxSlopeAngle", value);
    }
    public bool CharacterUseJumpPower
    {
        get => Get<bool>("CharacterUseJumpPower")!;
        set => Set("CharacterUseJumpPower", value);
    }
    public double CharacterWalkSpeed
    {
        get => Get<double>("CharacterWalkSpeed")!;
        set => Set("CharacterWalkSpeed", value);
    }
    public bool ClassicDeath
    {
        get => Get<bool>("ClassicDeath")!;
        set => Set("ClassicDeath", value);
    }
    public bool CreateDefaultPlayerModule
    {
        get => Get<bool>("CreateDefaultPlayerModule")!;
        set => Set("CreateDefaultPlayerModule", value);
    }
    public Enum.DevCameraOcclusionMode DevCameraOcclusionMode
    {
        get => Get<Enum.DevCameraOcclusionMode>("DevCameraOcclusionMode")!;
        set => Set("DevCameraOcclusionMode", value);
    }
    public Enum.DevComputerCameraMovementMode DevComputerCameraMovementMode
    {
        get => Get<Enum.DevComputerCameraMovementMode>("DevComputerCameraMovementMode")!;
        set => Set("DevComputerCameraMovementMode", value);
    }
    public Enum.DevComputerMovementMode DevComputerMovementMode
    {
        get => Get<Enum.DevComputerMovementMode>("DevComputerMovementMode")!;
        set => Set("DevComputerMovementMode", value);
    }
    public Enum.DevTouchCameraMovementMode DevTouchCameraMovementMode
    {
        get => Get<Enum.DevTouchCameraMovementMode>("DevTouchCameraMovementMode")!;
        set => Set("DevTouchCameraMovementMode", value);
    }
    public Enum.DevTouchMovementMode DevTouchMovementMode
    {
        get => Get<Enum.DevTouchMovementMode>("DevTouchMovementMode")!;
        set => Set("DevTouchMovementMode", value);
    }
    public Enum.LoadDynamicHeads EnableDynamicHeads
    {
        get => Get<Enum.LoadDynamicHeads>("EnableDynamicHeads")!;
        set => Set("EnableDynamicHeads", value);
    }
    public bool EnableMouseLockOption
    {
        get => Get<bool>("EnableMouseLockOption")!;
        set => Set("EnableMouseLockOption", value);
    }
    public Enum.GameAvatarType GameSettingsAvatar
    {
        get => Get<Enum.GameAvatarType>("GameSettingsAvatar")!;
        set => Set("GameSettingsAvatar", value);
    }
    public Enum.R15CollisionType GameSettingsR15Collision
    {
        get => Get<Enum.R15CollisionType>("GameSettingsR15Collision")!;
        set => Set("GameSettingsR15Collision", value);
    }
    public double HealthDisplayDistance
    {
        get => Get<double>("HealthDisplayDistance")!;
        set => Set("HealthDisplayDistance", value);
    }
    public bool LoadCharacterAppearance
    {
        get => Get<bool>("LoadCharacterAppearance")!;
        set => Set("LoadCharacterAppearance", value);
    }
    public Enum.LoadCharacterLayeredClothing LoadCharacterLayeredClothing
    {
        get => Get<Enum.LoadCharacterLayeredClothing>("LoadCharacterLayeredClothing")!;
        set => Set("LoadCharacterLayeredClothing", value);
    }
    public Enum.CharacterControlMode LuaCharacterController
    {
        get => Get<Enum.CharacterControlMode>("LuaCharacterController")!;
        set => Set("LuaCharacterController", value);
    }
    public double NameDisplayDistance
    {
        get => Get<double>("NameDisplayDistance")!;
        set => Set("NameDisplayDistance", value);
    }
    public double PlayerModuleStatus
    {
        get => Get<double>("PlayerModuleStatus")!;
        set => Set("PlayerModuleStatus", value);
    }
    public Enum.RolloutState UseImprovedCharacterEvents
    {
        get => Get<Enum.RolloutState>("UseImprovedCharacterEvents")!;
        set => Set("UseImprovedCharacterEvents", value);
    }
    public bool UserEmotesEnabled
    {
        get => Get<bool>("UserEmotesEnabled")!;
        set => Set("UserEmotesEnabled", value);
    }
}

public partial class StateMachine : Instance
{
    protected internal StateMachine(Handle handle) : base(handle) { }
    public StateMachine() : base(Create("StateMachine")) { }
    public StateMachine(Instance? parent) : base(Create("StateMachine")) => Parent = parent!;
    public Signal StateChanged
    {
        get => Get<Signal>("StateChanged")!;
    }
    public object? GetState() => Call<object?>("GetState", [])!;
    public object? SetState(string next) => Call<object?>("SetState", [next])!;
}

public partial class Stats : Service
{
    protected internal Stats(Handle handle) : base(handle) { }
    public object? GetTotalMemoryUsageMb(params object?[] arguments) => Call<object?>("GetTotalMemoryUsageMb", arguments)!;
}

public partial class StringValue : ValueBase
{
    protected internal StringValue(Handle handle) : base(handle) { }
    public StringValue() : base(Create("StringValue")) { }
    public StringValue(Instance? parent) : base(Create("StringValue")) => Parent = parent!;
    public string Value
    {
        get => Get<string>("Value")!;
        set => Set("Value", value);
    }
}

public partial class Studio : Service
{
    protected internal Studio(Handle handle) : base(handle) { }
    public bool ReduceMotion
    {
        get => Get<bool>("ReduceMotion")!;
        set => Set("ReduceMotion", value);
    }
    public object? Settings
    {
        get => Get<object?>("Settings")!;
        set => Set("Settings", value);
    }
    public StudioTheme StudioTheme
    {
        get => Get<StudioTheme>("StudioTheme")!;
        set => Set("StudioTheme", value);
    }
    public StudioTheme Theme
    {
        get => Get<StudioTheme>("Theme")!;
        set => Set("Theme", value);
    }
    public Signal ThemeChanged
    {
        get => Get<Signal>("ThemeChanged")!;
    }
    public string ThemeName
    {
        get => Get<string>("ThemeName")!;
        set => Set("ThemeName", value);
    }
    public Signal Pipe
    {
        get => Get<Signal>("Pipe")!;
    }
    public Signal SettingChanged
    {
        get => Get<Signal>("SettingChanged")!;
    }
    public object? GetAvailableThemes() => Call<object?>("GetAvailableThemes", [])!;
    public object? GetSetting(string key) => Call<object?>("GetSetting", [key])!;
    public object? GetSettings() => Call<object?>("GetSettings", [])!;
    public object? Reload() => Call<object?>("Reload", [])!;
    public object? ReportInternalEditorError(string detail) => Call<object?>("ReportInternalEditorError", [detail])!;
    public object? ResetSettings() => Call<object?>("ResetSettings", [])!;
    public object? Save() => Call<object?>("Save", [])!;
    public object? SetSetting(string key, object? v = null) => Call<object?>("SetSetting", [key, v])!;
    public object? Test() => Call<object?>("Test", [])!;
}

public partial class StudioService : Service
{
    protected internal StudioService(Handle handle) : base(handle) { }
    public object? ActiveScript
    {
        get => Get<object?>("ActiveScript")!;
        set => Set("ActiveScript", value);
    }
    public bool DraggerSolveConstraints
    {
        get => Get<bool>("DraggerSolveConstraints")!;
        set => Set("DraggerSolveConstraints", value);
    }
    public bool DrawConstraintsOnTop
    {
        get => Get<bool>("DrawConstraintsOnTop")!;
        set => Set("DrawConstraintsOnTop", value);
    }
    public double GridSize
    {
        get => Get<double>("GridSize")!;
        set => Set("GridSize", value);
    }
    public double RotateIncrement
    {
        get => Get<double>("RotateIncrement")!;
        set => Set("RotateIncrement", value);
    }
    public object? Secrets
    {
        get => Get<object?>("Secrets")!;
        set => Set("Secrets", value);
    }
    public bool ShowConstraintDetails
    {
        get => Get<bool>("ShowConstraintDetails")!;
        set => Set("ShowConstraintDetails", value);
    }
    public object? ShowWeldDetails
    {
        get => Get<object?>("ShowWeldDetails")!;
        set => Set("ShowWeldDetails", value);
    }
    public string StudioLocaleId
    {
        get => Get<string>("StudioLocaleId")!;
        set => Set("StudioLocaleId", value);
    }
    public bool UseLocalSpace
    {
        get => Get<bool>("UseLocalSpace")!;
        set => Set("UseLocalSpace", value);
    }
    public object? GetClassIcon(string class_name) => Call<object?>("GetClassIcon", [class_name])!;
    public object? GetUserId() => Call<object?>("GetUserId", [])!;
    public object? PromptImportFile() => Call<object?>("PromptImportFile", [])!;
    public Task<object?> PromptImportFileAsync() => CallAsync<object?>("PromptImportFileAsync", []);
    public object? PromptImportFiles() => Call<object?>("PromptImportFiles", [])!;
    public Task<object?> PromptImportFilesAsync() => CallAsync<object?>("PromptImportFilesAsync", []);
}

public partial class StudioTheme : Instance
{
    protected internal StudioTheme(Handle handle) : base(handle) { }
    public Color3 GetColor(Enum.StudioStyleGuideColor role, Enum.StudioStyleGuideModifier? modifier = null) => Call<Color3>("GetColor", [role, modifier])!;
}

public partial class StudioThemeService : Service
{
    protected internal StudioThemeService(Handle handle) : base(handle) { }
    public bool ExplorerHidden
    {
        get => Get<bool>("ExplorerHidden")!;
        set => Set("ExplorerHidden", value);
    }
    public object? SelectedTheme
    {
        get => Get<object?>("SelectedTheme")!;
        set => Set("SelectedTheme", value);
    }
    public object? StudioTheme
    {
        get => Get<object?>("StudioTheme")!;
        set => Set("StudioTheme", value);
    }
    public object? Theme
    {
        get => Get<object?>("Theme")!;
        set => Set("Theme", value);
    }
    public object? ThemeObject
    {
        get => Get<object?>("ThemeObject")!;
        set => Set("ThemeObject", value);
    }
    public object? _Intents
    {
        get => Get<object?>("_Intents")!;
        set => Set("_Intents", value);
    }
    public Signal StudioThemeChanged
    {
        get => Get<Signal>("StudioThemeChanged")!;
    }
    public Signal ThemeChanged
    {
        get => Get<Signal>("ThemeChanged")!;
    }
    public object? ChangeLayoutSettings(double? padding = null, double? header_height = null, double? bottom_padding = null) => Call<object?>("ChangeLayoutSettings", [padding, header_height, bottom_padding])!;
    public object? DockWindow(string name, string anchor_ok, bool? full_span = null) => Call<object?>("DockWindow", [name, anchor_ok, full_span])!;
    public object? ExportThemeAsJson() => Call<object?>("ExportThemeAsJson", [])!;
    public object? GetDockResizeState() => Call<object?>("GetDockResizeState", [])!;
    public object? GetTheme() => Call<object?>("GetTheme", [])!;
    public object? GetWindowDock(string name) => Call<object?>("GetWindowDock", [name])!;
    public object? InitRenderer() => Call<object?>("InitRenderer", [])!;
    public object? LoadThemeJson() => Call<object?>("LoadThemeJson", [])!;
    public object? MakeUIBoxed() => Call<object?>("MakeUIBoxed", [])!;
    public object? MakeUIPadded() => Call<object?>("MakeUIPadded", [])!;
    public object? PreviewDockWindow(string name, string anchor_ok, bool? full_span = null, double? weight = null) => Call<object?>("PreviewDockWindow", [name, anchor_ok, full_span, weight])!;
    public object? ResetDocking() => Call<object?>("ResetDocking", [])!;
    public object? ResizeDockWindow(string name, object? arg2 = null, object? arg3 = null, object? arg4 = null, object? arg5 = null, double? edges = null) => Call<object?>("ResizeDockWindow", [name, arg2, arg3, arg4, arg5, edges])!;
    public object? SetDockResizeState(params object?[] arguments) => Call<object?>("SetDockResizeState", arguments)!;
    public object? SetDockWindowVisible(string name, bool visible) => Call<object?>("SetDockWindowVisible", [name, visible])!;
    public object? SetTheme() => Call<object?>("SetTheme", [])!;
    public object? UndockWindow(string name, bool visible) => Call<object?>("UndockWindow", [name, visible])!;
}

public partial class SunLightEffect : LightingEffect
{
    protected internal SunLightEffect(Handle handle) : base(handle) { }
    public SunLightEffect() : base(Create("SunLightEffect")) { }
    public SunLightEffect(Instance? parent) : base(Create("SunLightEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class SunRaysEffect : LightingEffect
{
    protected internal SunRaysEffect(Handle handle) : base(handle) { }
    public SunRaysEffect() : base(Create("SunRaysEffect")) { }
    public SunRaysEffect(Instance? parent) : base(Create("SunRaysEffect")) => Parent = parent!;
}

public partial class SurfaceAppearance : Instance
{
    protected internal SurfaceAppearance(Handle handle) : base(handle) { }
    public SurfaceAppearance() : base(Create("SurfaceAppearance")) { }
    public SurfaceAppearance(Instance? parent) : base(Create("SurfaceAppearance")) => Parent = parent!;
    public object? AlphaMode
    {
        get => Get<object?>("AlphaMode")!;
        set => Set("AlphaMode", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public double EmissiveStrength
    {
        get => Get<double>("EmissiveStrength")!;
        set => Set("EmissiveStrength", value);
    }
    public Color3 EmissiveTint
    {
        get => Get<Color3>("EmissiveTint")!;
        set => Set("EmissiveTint", value);
    }
    public object? ResampleMode
    {
        get => Get<object?>("ResampleMode")!;
        set => Set("ResampleMode", value);
    }
    public object? ResamplerMode
    {
        get => Get<object?>("ResamplerMode")!;
        set => Set("ResamplerMode", value);
    }
    public string TexturePackContent
    {
        get => Get<string>("TexturePackContent")!;
        set => Set("TexturePackContent", value);
    }
    public string ColorMap
    {
        get => Get<string>("ColorMap")!;
        set => Set("ColorMap", value);
    }
    public string EmissiveMap
    {
        get => Get<string>("EmissiveMap")!;
        set => Set("EmissiveMap", value);
    }
    public string EmissiveMask
    {
        get => Get<string>("EmissiveMask")!;
        set => Set("EmissiveMask", value);
    }
    public string MetalnessMap
    {
        get => Get<string>("MetalnessMap")!;
        set => Set("MetalnessMap", value);
    }
    public string NormalMap
    {
        get => Get<string>("NormalMap")!;
        set => Set("NormalMap", value);
    }
    public string RoughnessMap
    {
        get => Get<string>("RoughnessMap")!;
        set => Set("RoughnessMap", value);
    }
}

public partial class SurfaceGui : Instance
{
    protected internal SurfaceGui(Handle handle) : base(handle) { }
    public SurfaceGui() : base(Create("SurfaceGui")) { }
    public SurfaceGui(Instance? parent) : base(Create("SurfaceGui")) => Parent = parent!;
    public bool Active
    {
        get => Get<bool>("Active")!;
        set => Set("Active", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public bool AlwaysOnTop
    {
        get => Get<bool>("AlwaysOnTop")!;
        set => Set("AlwaysOnTop", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public Vector2 CanvasSize
    {
        get => Get<Vector2>("CanvasSize")!;
        set => Set("CanvasSize", value);
    }
    public bool ClipsDescendants
    {
        get => Get<bool>("ClipsDescendants")!;
        set => Set("ClipsDescendants", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Face
    {
        get => Get<object?>("Face")!;
        set => Set("Face", value);
    }
    public Enum.RolloutState InputSinkEnabled
    {
        get => Get<Enum.RolloutState>("InputSinkEnabled")!;
        set => Set("InputSinkEnabled", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public double MaxDistance
    {
        get => Get<double>("MaxDistance")!;
        set => Set("MaxDistance", value);
    }
    public double PixelsPerStud
    {
        get => Get<double>("PixelsPerStud")!;
        set => Set("PixelsPerStud", value);
    }
    public object? Shape
    {
        get => Get<object?>("Shape")!;
        set => Set("Shape", value);
    }
    public object? SizingMode
    {
        get => Get<object?>("SizingMode")!;
        set => Set("SizingMode", value);
    }
    public double ToolPunchThroughDistance
    {
        get => Get<double>("ToolPunchThroughDistance")!;
        set => Set("ToolPunchThroughDistance", value);
    }
    public double ZOffset
    {
        get => Get<double>("ZOffset")!;
        set => Set("ZOffset", value);
    }
}

public partial class SurfaceLight : Light
{
    protected internal SurfaceLight(Handle handle) : base(handle) { }
    public SurfaceLight() : base(Create("SurfaceLight")) { }
    public SurfaceLight(Instance? parent) : base(Create("SurfaceLight")) => Parent = parent!;
    public double Angle
    {
        get => Get<double>("Angle")!;
        set => Set("Angle", value);
    }
    public new object? Brightness
    {
        get => Get<object?>("Brightness")!;
        set => Set("Brightness", value);
    }
    public new object? Color
    {
        get => Get<object?>("Color")!;
        set => Set("Color", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Face
    {
        get => Get<object?>("Face")!;
        set => Set("Face", value);
    }
    public double Range
    {
        get => Get<double>("Range")!;
        set => Set("Range", value);
    }
    public new object? Shadows
    {
        get => Get<object?>("Shadows")!;
        set => Set("Shadows", value);
    }
}

public partial class SyntaxHighlighter : Instance
{
    protected internal SyntaxHighlighter(Handle handle) : base(handle) { }
    public SyntaxHighlighter() : base(Create("SyntaxHighlighter")) { }
    public SyntaxHighlighter(Instance? parent) : base(Create("SyntaxHighlighter")) => Parent = parent!;
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public string Language
    {
        get => Get<string>("Language")!;
        set => Set("Language", value);
    }
    public object? Luau
    {
        get => Get<object?>("Luau")!;
        set => Set("Luau", value);
    }
    public object? None
    {
        get => Get<object?>("None")!;
        set => Set("None", value);
    }
    public double RuleCount
    {
        get => Get<double>("RuleCount")!;
        set => Set("RuleCount", value);
    }
    public Color3 Rules
    {
        get => Get<Color3>("Rules")!;
        set => Set("Rules", value);
    }
    public object? AddKeyword(Color3 color3) => Call<object?>("AddKeyword", [color3])!;
    public object? AddRegex(Color3 color3, string pattern) => Call<object?>("AddRegex", [color3, pattern])!;
    public object? AddRule(string kind_name, Color3 color3, string pattern, string? tail = null) => Call<object?>("AddRule", [kind_name, color3, pattern, tail])!;
    public object? ClearRules() => Call<object?>("ClearRules", [])!;
}

public partial class TaskScheduler : Service
{
    protected internal TaskScheduler(Handle handle) : base(handle) { }
    public double PendingTaskCount
    {
        get => Get<double>("PendingTaskCount")!;
        set => Set("PendingTaskCount", value);
    }
    public object? CancelAll(params object?[] arguments) => Call<object?>("CancelAll", arguments)!;
}

public partial class Team : Instance
{
    protected internal Team(Handle handle) : base(handle) { }
    public Team() : base(Create("Team")) { }
    public Team(Instance? parent) : base(Create("Team")) => Parent = parent!;
    public bool AllowTeamChangeOnTouch
    {
        get => Get<bool>("AllowTeamChangeOnTouch")!;
        set => Set("AllowTeamChangeOnTouch", value);
    }
    public bool AutoAssignable
    {
        get => Get<bool>("AutoAssignable")!;
        set => Set("AutoAssignable", value);
    }
    public bool Neutral
    {
        get => Get<bool>("Neutral")!;
        set => Set("Neutral", value);
    }
    public Color3 TeamColor
    {
        get => Get<Color3>("TeamColor")!;
        set => Set("TeamColor", value);
    }
    public double TeamOrder
    {
        get => Get<double>("TeamOrder")!;
        set => Set("TeamOrder", value);
    }
}

public partial class Teams : Service
{
    protected internal Teams(Handle handle) : base(handle) { }
    public object? FindChildByName(string name) => Call<object?>("FindChildByName", [name])!;
    public object? GetTeamFromName(string name) => Call<object?>("GetTeamFromName", [name])!;
    public object? GetTeams() => Call<object?>("GetTeams", [])!;
}

public partial class TeleportService : Service
{
    protected internal TeleportService(Handle handle) : base(handle) { }
    public object? GetLocalPlayerTeleportData() => Call<object?>("GetLocalPlayerTeleportData", [])!;
    public object? GetTeleportSetting(string name) => Call<object?>("GetTeleportSetting", [name])!;
    public object? SetTeleportGui() => Call<object?>("SetTeleportGui", [])!;
    public object? SetTeleportSetting(string name) => Call<object?>("SetTeleportSetting", [name])!;
    public object? Teleport() => Call<object?>("Teleport", [])!;
    public Task<object?> TeleportAsync() => CallAsync<object?>("TeleportAsync", []);
    public object? TeleportToPlaceInstance() => Call<object?>("TeleportToPlaceInstance", [])!;
}

public partial class TemplateService : Service
{
    protected internal TemplateService(Handle handle) : base(handle) { }
    public object? ExportClientExe() => Call<object?>("ExportClientExe", [])!;
    public object? ExportServerExe() => Call<object?>("ExportServerExe", [])!;
    public object? ExportSinglePlayerExe() => Call<object?>("ExportSinglePlayerExe", [])!;
}

public partial class TemporalAntiAliasingEffect : LightingEffect
{
    protected internal TemporalAntiAliasingEffect(Handle handle) : base(handle) { }
    public TemporalAntiAliasingEffect() : base(Create("TemporalAntiAliasingEffect")) { }
    public TemporalAntiAliasingEffect(Instance? parent) : base(Create("TemporalAntiAliasingEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect_
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class TerminalService : Service
{
    protected internal TerminalService(Handle handle) : base(handle) { }
    public object? ClearHistory() => Call<object?>("ClearHistory", [])!;
    public object? CloseTerminal() => Call<object?>("CloseTerminal", [])!;
    public object? Execute(object? arg1, string command) => Call<object?>("Execute", [arg1, command])!;
    public object? GetExitCode() => Call<object?>("GetExitCode", [])!;
    public object? GetHistory() => Call<object?>("GetHistory", [])!;
    public object? GetShellName() => Call<object?>("GetShellName", [])!;
    public object? IsRunning() => Call<object?>("IsRunning", [])!;
    public object? ReadOutput() => Call<object?>("ReadOutput", [])!;
    public object? WriteInput(object? arg1, string arg2) => Call<object?>("WriteInput", [arg1, arg2])!;
}

public partial class Terrain : Service
{
    protected internal Terrain(Handle handle) : base(handle) { }
    public Enum.TerrainAcquisitionMethod AcquisitionMethod
    {
        get => Get<Enum.TerrainAcquisitionMethod>("AcquisitionMethod")!;
        set => Set("AcquisitionMethod", value);
    }
    public Enum.InputType BackSurfaceInput
    {
        get => Get<Enum.InputType>("BackSurfaceInput")!;
        set => Set("BackSurfaceInput", value);
    }
    public Enum.InputType BottomSurfaceInput
    {
        get => Get<Enum.InputType>("BottomSurfaceInput")!;
        set => Set("BottomSurfaceInput", value);
    }
    public double CancelledMeshJobs
    {
        get => Get<double>("CancelledMeshJobs")!;
        set => Set("CancelledMeshJobs", value);
    }
    public double ChunkSize
    {
        get => Get<double>("ChunkSize")!;
        set => Set("ChunkSize", value);
    }
    public bool Decoration
    {
        get => Get<bool>("Decoration")!;
        set => Set("Decoration", value);
    }
    public bool FlatShading
    {
        get => Get<bool>("FlatShading")!;
        set => Set("FlatShading", value);
    }
    public double FrameBudgetMs
    {
        get => Get<double>("FrameBudgetMs")!;
        set => Set("FrameBudgetMs", value);
    }
    public Enum.InputType FrontSurfaceInput
    {
        get => Get<Enum.InputType>("FrontSurfaceInput")!;
        set => Set("FrontSurfaceInput", value);
    }
    public double GrassDensity
    {
        get => Get<double>("GrassDensity")!;
        set => Set("GrassDensity", value);
    }
    public double GrassLength
    {
        get => Get<double>("GrassLength")!;
        set => Set("GrassLength", value);
    }
    public double GrassRenderDistance
    {
        get => Get<double>("GrassRenderDistance")!;
        set => Set("GrassRenderDistance", value);
    }
    public bool IsSmooth
    {
        get => Get<bool>("IsSmooth")!;
        set => Set("IsSmooth", value);
    }
    public bool IsStreaming
    {
        get => Get<bool>("IsStreaming")!;
        set => Set("IsStreaming", value);
    }
    public double IsoLevel
    {
        get => Get<double>("IsoLevel")!;
        set => Set("IsoLevel", value);
    }
    public double LastPrepareMs
    {
        get => Get<double>("LastPrepareMs")!;
        set => Set("LastPrepareMs", value);
    }
    public Enum.InputType LeftSurfaceInput
    {
        get => Get<Enum.InputType>("LeftSurfaceInput")!;
        set => Set("LeftSurfaceInput", value);
    }
    public object? MaterialColors
    {
        get => Get<object?>("MaterialColors")!;
        set => Set("MaterialColors", value);
    }
    public string MaterialVariant
    {
        get => Get<string>("MaterialVariant")!;
        set => Set("MaterialVariant", value);
    }
    public object? MaxExtents
    {
        get => Get<object?>("MaxExtents")!;
        set => Set("MaxExtents", value);
    }
    public double MeshCPUTimeMs
    {
        get => Get<double>("MeshCPUTimeMs")!;
        set => Set("MeshCPUTimeMs", value);
    }
    public double MeshLODDistance
    {
        get => Get<double>("MeshLODDistance")!;
        set => Set("MeshLODDistance", value);
    }
    public bool MeshLODEnabled
    {
        get => Get<bool>("MeshLODEnabled")!;
        set => Set("MeshLODEnabled", value);
    }
    public double MeshUploadBytes
    {
        get => Get<double>("MeshUploadBytes")!;
        set => Set("MeshUploadBytes", value);
    }
    public double QueuedChunkCount
    {
        get => Get<double>("QueuedChunkCount")!;
        set => Set("QueuedChunkCount", value);
    }
    public bool Raymarching
    {
        get => Get<bool>("Raymarching")!;
        set => Set("Raymarching", value);
    }
    public Enum.InputType RightSurfaceInput
    {
        get => Get<Enum.InputType>("RightSurfaceInput")!;
        set => Set("RightSurfaceInput", value);
    }
    public double StreamingRadius
    {
        get => Get<double>("StreamingRadius")!;
        set => Set("StreamingRadius", value);
    }
    public Enum.InputType TopSurfaceInput
    {
        get => Get<Enum.InputType>("TopSurfaceInput")!;
        set => Set("TopSurfaceInput", value);
    }
    public double ViewDistance
    {
        get => Get<double>("ViewDistance")!;
        set => Set("ViewDistance", value);
    }
    public double VoxelSize
    {
        get => Get<double>("VoxelSize")!;
        set => Set("VoxelSize", value);
    }
    public Color3 WaterColor
    {
        get => Get<Color3>("WaterColor")!;
        set => Set("WaterColor", value);
    }
    public double WaterReflectance
    {
        get => Get<double>("WaterReflectance")!;
        set => Set("WaterReflectance", value);
    }
    public double WaterTransparency
    {
        get => Get<double>("WaterTransparency")!;
        set => Set("WaterTransparency", value);
    }
    public double WaterWaveSize
    {
        get => Get<double>("WaterWaveSize")!;
        set => Set("WaterWaveSize", value);
    }
    public double WaterWaveSpeed
    {
        get => Get<double>("WaterWaveSpeed")!;
        set => Set("WaterWaveSpeed", value);
    }
    public object? AutowedgeCell() => Call<object?>("AutowedgeCell", [])!;
    public object? AutowedgeCells() => Call<object?>("AutowedgeCells", [])!;
    public object? CellCenterToWorld(double? x = null, double? y = null, double? z = null) => Call<object?>("CellCenterToWorld", [x, y, z])!;
    public object? CellCornerToWorld(double? x = null, double? y = null, double? z = null) => Call<object?>("CellCornerToWorld", [x, y, z])!;
    public object? Clear() => Call<object?>("Clear", [])!;
    public object? ConvertToSmooth() => Call<object?>("ConvertToSmooth", [])!;
    public object? CopyRegion(Region3int16 region) => Call<object?>("CopyRegion", [region])!;
    public object? CountCells() => Call<object?>("CountCells", [])!;
    public object? CreateHeightfield() => Call<object?>("CreateHeightfield", [])!;
    public object? Fill(double? pos_x = null, double? pos_y = null, double? pos_z = null, double? arg4 = null, double? arg5 = null) => Call<object?>("Fill", [pos_x, pos_y, pos_z, arg4, arg5])!;
    public object? FillBall(Vector3 center, double radius) => Call<object?>("FillBall", [center, radius])!;
    public object? FillBlock(CFrame cframe, Vector3 size) => Call<object?>("FillBlock", [cframe, size])!;
    public object? FillCylinder(CFrame cframe, double height, double radius) => Call<object?>("FillCylinder", [cframe, height, radius])!;
    public object? FillRegion(Region3 region, double? resolution = null) => Call<object?>("FillRegion", [region, resolution])!;
    public object? FillWedge(CFrame cframe, Vector3 size) => Call<object?>("FillWedge", [cframe, size])!;
    public object? GenerateArea(double? x = null, double? z = null, double? radius = null) => Call<object?>("GenerateArea", [x, z, radius])!;
    public object? GenerateChunk(double? cx = null, double? cz = null, double? radius = null) => Call<object?>("GenerateChunk", [cx, cz, radius])!;
    public object? GenerateMesh() => Call<object?>("GenerateMesh", [])!;
    public object? GetCell(double? x = null, double? y = null, double? z = null) => Call<object?>("GetCell", [x, y, z])!;
    public object? GetMaterialColor() => Call<object?>("GetMaterialColor", [])!;
    public object? GetStreamHeight(double arg1, double arg2) => Call<object?>("GetStreamHeight", [arg1, arg2])!;
    public object? GetVariant() => Call<object?>("GetVariant", [])!;
    public object? GetVoxel(double? x = null, double? y = null, double? z = null) => Call<object?>("GetVoxel", [x, y, z])!;
    public object? GetWaterCell(double? x = null, double? y = null, double? z = null) => Call<object?>("GetWaterCell", [x, y, z])!;
    public object? IsStreamReady(Vector3 arg1) => Call<object?>("IsStreamReady", [arg1])!;
    public object? PasteRegion(TerrainRegion region, Vector3int16 corner, bool? paste_empty = null) => Call<object?>("PasteRegion", [region, corner, paste_empty])!;
    public object? ReadVoxelChannels(Region3 region, double? resolution = null) => Call<object?>("ReadVoxelChannels", [region, resolution])!;
    public object? ReadVoxelVariants(Region3 region, double? resolution = null) => Call<object?>("ReadVoxelVariants", [region, resolution])!;
    public object? ReadVoxels(Region3 region, double? resolution = null) => Call<object?>("ReadVoxels", [region, resolution])!;
    public object? ReplaceMaterial(Region3 region, double? resolution = null) => Call<object?>("ReplaceMaterial", [region, resolution])!;
    public object? SetCell(double? x = null, double? y = null, double? z = null) => Call<object?>("SetCell", [x, y, z])!;
    public object? SetCells(Region3int16 region) => Call<object?>("SetCells", [region])!;
    public object? SetMaterialColor(object? arg1, Color3 arg2) => Call<object?>("SetMaterialColor", [arg1, arg2])!;
    public object? SetVariant(string name) => Call<object?>("SetVariant", [name])!;
    public object? SetVoxel(double? x, double? y, double? z, double occupancy) => Call<object?>("SetVoxel", [x, y, z, occupancy])!;
    public object? SetWaterCell(double? x = null, double? y = null, double? z = null) => Call<object?>("SetWaterCell", [x, y, z])!;
    public object? StartStreaming() => Call<object?>("StartStreaming", [])!;
    public object? StopStreaming() => Call<object?>("StopStreaming", [])!;
    public object? WorldToCell(Vector3 position) => Call<object?>("WorldToCell", [position])!;
    public object? WorldToCellPreferEmpty(Vector3 position) => Call<object?>("WorldToCellPreferEmpty", [position])!;
    public object? WorldToCellPreferSolid(Vector3 position) => Call<object?>("WorldToCellPreferSolid", [position])!;
    public object? WriteVoxelChannels(Region3 region, double? resolution = null) => Call<object?>("WriteVoxelChannels", [region, resolution])!;
    public object? WriteVoxels(Region3 region, double? resolution = null) => Call<object?>("WriteVoxels", [region, resolution])!;
}

public partial class TextBox : GuiObject
{
    protected internal TextBox(Handle handle) : base(handle) { }
    public TextBox() : base(Create("TextBox")) { }
    public TextBox(Instance? parent) : base(Create("TextBox")) => Parent = parent!;
    public bool AutoClose
    {
        get => Get<bool>("AutoClose")!;
        set => Set("AutoClose", value);
    }
    public bool AutoCloseQuotes
    {
        get => Get<bool>("AutoCloseQuotes")!;
        set => Set("AutoCloseQuotes", value);
    }
    public bool AutoIndent
    {
        get => Get<bool>("AutoIndent")!;
        set => Set("AutoIndent", value);
    }
    public bool AutoIndentBrackets
    {
        get => Get<bool>("AutoIndentBrackets")!;
        set => Set("AutoIndentBrackets", value);
    }
    public bool BlockCaret
    {
        get => Get<bool>("BlockCaret")!;
        set => Set("BlockCaret", value);
    }
    public Color3 BracketMatchColor3
    {
        get => Get<Color3>("BracketMatchColor3")!;
        set => Set("BracketMatchColor3", value);
    }
    public bool BracketMatching
    {
        get => Get<bool>("BracketMatching")!;
        set => Set("BracketMatching", value);
    }
    public Color3 CaretColor3
    {
        get => Get<Color3>("CaretColor3")!;
        set => Set("CaretColor3", value);
    }
    public Vector2 CaretScreenPosition
    {
        get => Get<Vector2>("CaretScreenPosition")!;
        set => Set("CaretScreenPosition", value);
    }
    public bool ClearTextOnFocus
    {
        get => Get<bool>("ClearTextOnFocus")!;
        set => Set("ClearTextOnFocus", value);
    }
    public bool CodeEditor
    {
        get => Get<bool>("CodeEditor")!;
        set => Set("CodeEditor", value);
    }
    public Color3 CurrentLineColor3
    {
        get => Get<Color3>("CurrentLineColor3")!;
        set => Set("CurrentLineColor3", value);
    }
    public double CursorPosition
    {
        get => Get<double>("CursorPosition")!;
        set => Set("CursorPosition", value);
    }
    public double DiagnosticCount
    {
        get => Get<double>("DiagnosticCount")!;
        set => Set("DiagnosticCount", value);
    }
    public double EditorLineHeight
    {
        get => Get<double>("EditorLineHeight")!;
        set => Set("EditorLineHeight", value);
    }
    public double EditorPadding
    {
        get => Get<double>("EditorPadding")!;
        set => Set("EditorPadding", value);
    }
    public bool FindCaseSensitive
    {
        get => Get<bool>("FindCaseSensitive")!;
        set => Set("FindCaseSensitive", value);
    }
    public Color3 FindMatchColor3
    {
        get => Get<Color3>("FindMatchColor3")!;
        set => Set("FindMatchColor3", value);
    }
    public string FindQuery
    {
        get => Get<string>("FindQuery")!;
        set => Set("FindQuery", value);
    }
    public bool FindVisible
    {
        get => Get<bool>("FindVisible")!;
        set => Set("FindVisible", value);
    }
    public Color3 FocusColor3
    {
        get => Get<Color3>("FocusColor3")!;
        set => Set("FocusColor3", value);
    }
    public bool FocusIndicatorVisible
    {
        get => Get<bool>("FocusIndicatorVisible")!;
        set => Set("FocusIndicatorVisible", value);
    }
    public string Font
    {
        get => Get<string>("Font")!;
        set => Set("Font", value);
    }
    public object? FontFace
    {
        get => Get<object?>("FontFace")!;
        set => Set("FontFace", value);
    }
    public Color3 GutterColor3
    {
        get => Get<Color3>("GutterColor3")!;
        set => Set("GutterColor3", value);
    }
    public bool HighlightActiveIndentGuide
    {
        get => Get<bool>("HighlightActiveIndentGuide")!;
        set => Set("HighlightActiveIndentGuide", value);
    }
    public bool HighlightCurrentLine
    {
        get => Get<bool>("HighlightCurrentLine")!;
        set => Set("HighlightCurrentLine", value);
    }
    public Color3 IndentGuideColor3
    {
        get => Get<Color3>("IndentGuideColor3")!;
        set => Set("IndentGuideColor3", value);
    }
    public bool KeyHandled
    {
        get => Get<bool>("KeyHandled")!;
        set => Set("KeyHandled", value);
    }
    public double LineCount
    {
        get => Get<double>("LineCount")!;
        set => Set("LineCount", value);
    }
    public Color3 LineNumberColor3
    {
        get => Get<Color3>("LineNumberColor3")!;
        set => Set("LineNumberColor3", value);
    }
    public double MaxLength
    {
        get => Get<double>("MaxLength")!;
        set => Set("MaxLength", value);
    }
    public double MaxUndoEntries
    {
        get => Get<double>("MaxUndoEntries")!;
        set => Set("MaxUndoEntries", value);
    }
    public Color3 MinimapColor3
    {
        get => Get<Color3>("MinimapColor3")!;
        set => Set("MinimapColor3", value);
    }
    public double MinimapWidth
    {
        get => Get<double>("MinimapWidth")!;
        set => Set("MinimapWidth", value);
    }
    public double MouseWheelScrollLines
    {
        get => Get<double>("MouseWheelScrollLines")!;
        set => Set("MouseWheelScrollLines", value);
    }
    public bool MultiLine
    {
        get => Get<bool>("MultiLine")!;
        set => Set("MultiLine", value);
    }
    public Color3 PlaceholderColor3
    {
        get => Get<Color3>("PlaceholderColor3")!;
        set => Set("PlaceholderColor3", value);
    }
    public string PlaceholderText
    {
        get => Get<string>("PlaceholderText")!;
        set => Set("PlaceholderText", value);
    }
    public bool RelativeLineNumbers
    {
        get => Get<bool>("RelativeLineNumbers")!;
        set => Set("RelativeLineNumbers", value);
    }
    public bool RichText
    {
        get => Get<bool>("RichText")!;
        set => Set("RichText", value);
    }
    public double ScrollX
    {
        get => Get<double>("ScrollX")!;
        set => Set("ScrollX", value);
    }
    public double ScrollY
    {
        get => Get<double>("ScrollY")!;
        set => Set("ScrollY", value);
    }
    public Color3 ScrollbarColor3
    {
        get => Get<Color3>("ScrollbarColor3")!;
        set => Set("ScrollbarColor3", value);
    }
    public double ScrollbarWidth
    {
        get => Get<double>("ScrollbarWidth")!;
        set => Set("ScrollbarWidth", value);
    }
    public bool SelectAllOnFocus
    {
        get => Get<bool>("SelectAllOnFocus")!;
        set => Set("SelectAllOnFocus", value);
    }
    public string SelectedText
    {
        get => Get<string>("SelectedText")!;
        set => Set("SelectedText", value);
    }
    public Color3 SelectionColor3
    {
        get => Get<Color3>("SelectionColor3")!;
        set => Set("SelectionColor3", value);
    }
    public double SelectionEnd
    {
        get => Get<double>("SelectionEnd")!;
        set => Set("SelectionEnd", value);
    }
    public double SelectionStart
    {
        get => Get<double>("SelectionStart")!;
        set => Set("SelectionStart", value);
    }
    public double SelectionTransparency
    {
        get => Get<double>("SelectionTransparency")!;
        set => Set("SelectionTransparency", value);
    }
    public bool ShowFindHighlights
    {
        get => Get<bool>("ShowFindHighlights")!;
        set => Set("ShowFindHighlights", value);
    }
    public bool ShowGutterSeparator
    {
        get => Get<bool>("ShowGutterSeparator")!;
        set => Set("ShowGutterSeparator", value);
    }
    public bool ShowIndentGuides
    {
        get => Get<bool>("ShowIndentGuides")!;
        set => Set("ShowIndentGuides", value);
    }
    public bool ShowLineNumbers
    {
        get => Get<bool>("ShowLineNumbers")!;
        set => Set("ShowLineNumbers", value);
    }
    public bool ShowMinimap
    {
        get => Get<bool>("ShowMinimap")!;
        set => Set("ShowMinimap", value);
    }
    public bool ShowScrollbar
    {
        get => Get<bool>("ShowScrollbar")!;
        set => Set("ShowScrollbar", value);
    }
    public bool ShowWhitespace
    {
        get => Get<bool>("ShowWhitespace")!;
        set => Set("ShowWhitespace", value);
    }
    public bool SmartBackspace
    {
        get => Get<bool>("SmartBackspace")!;
        set => Set("SmartBackspace", value);
    }
    public bool SmartHome
    {
        get => Get<bool>("SmartHome")!;
        set => Set("SmartHome", value);
    }
    public bool SmoothCaret
    {
        get => Get<bool>("SmoothCaret")!;
        set => Set("SmoothCaret", value);
    }
    public bool SmoothScrolling
    {
        get => Get<bool>("SmoothScrolling")!;
        set => Set("SmoothScrolling", value);
    }
    public double SyntaxHighlightMaxBytes
    {
        get => Get<double>("SyntaxHighlightMaxBytes")!;
        set => Set("SyntaxHighlightMaxBytes", value);
    }
    public double TabSize
    {
        get => Get<double>("TabSize")!;
        set => Set("TabSize", value);
    }
    public bool TabSpaces
    {
        get => Get<bool>("TabSpaces")!;
        set => Set("TabSpaces", value);
    }
    public string Text
    {
        get => Get<string>("Text")!;
        set => Set("Text", value);
    }
    public double TextBufferCapacity
    {
        get => Get<double>("TextBufferCapacity")!;
        set => Set("TextBufferCapacity", value);
    }
    public double TextByteLength
    {
        get => Get<double>("TextByteLength")!;
        set => Set("TextByteLength", value);
    }
    public Color3 TextColor3
    {
        get => Get<Color3>("TextColor3")!;
        set => Set("TextColor3", value);
    }
    public bool TextEditable
    {
        get => Get<bool>("TextEditable")!;
        set => Set("TextEditable", value);
    }
    public double TextPadding
    {
        get => Get<double>("TextPadding")!;
        set => Set("TextPadding", value);
    }
    public bool TextScaled
    {
        get => Get<bool>("TextScaled")!;
        set => Set("TextScaled", value);
    }
    public double TextSize
    {
        get => Get<double>("TextSize")!;
        set => Set("TextSize", value);
    }
    public double TextStrokeTransparency
    {
        get => Get<double>("TextStrokeTransparency")!;
        set => Set("TextStrokeTransparency", value);
    }
    public double TextTransparency
    {
        get => Get<double>("TextTransparency")!;
        set => Set("TextTransparency", value);
    }
    public Enum.TextTruncate TextTruncate
    {
        get => Get<Enum.TextTruncate>("TextTruncate")!;
        set => Set("TextTruncate", value);
    }
    public bool TextWrapped
    {
        get => Get<bool>("TextWrapped")!;
        set => Set("TextWrapped", value);
    }
    public object? TextXAlignment
    {
        get => Get<object?>("TextXAlignment")!;
        set => Set("TextXAlignment", value);
    }
    public object? TextYAlignment
    {
        get => Get<object?>("TextYAlignment")!;
        set => Set("TextYAlignment", value);
    }
    public bool WordWrap
    {
        get => Get<bool>("WordWrap")!;
        set => Set("WordWrap", value);
    }
    public Signal ColorActivated
    {
        get => Get<Signal>("ColorActivated")!;
    }
    public Signal FocusLost
    {
        get => Get<Signal>("FocusLost")!;
    }
    public Signal Focused
    {
        get => Get<Signal>("Focused")!;
    }
    public Signal KeyDown
    {
        get => Get<Signal>("KeyDown")!;
    }
    public Signal TextChanged
    {
        get => Get<Signal>("TextChanged")!;
    }
    public Signal ValueActivated
    {
        get => Get<Signal>("ValueActivated")!;
    }
    public object? AddCursorAbove(params object?[] arguments) => Call<object?>("AddCursorAbove", arguments)!;
    public object? AddCursorBelow(params object?[] arguments) => Call<object?>("AddCursorBelow", arguments)!;
    public object? AddNextOccurrence(params object?[] arguments) => Call<object?>("AddNextOccurrence", arguments)!;
    public object? CaptureFocus() => Call<object?>("CaptureFocus", [])!;
    public object? ClearDiagnostics() => Call<object?>("ClearDiagnostics", [])!;
    public object? ClearSelection() => Call<object?>("ClearSelection", [])!;
    public object? CloseFind() => Call<object?>("CloseFind", [])!;
    public object? CopySelection() => Call<object?>("CopySelection", [])!;
    public object? CursorCount(params object?[] arguments) => Call<object?>("CursorCount", arguments)!;
    public object? CursorUndo(params object?[] arguments) => Call<object?>("CursorUndo", arguments)!;
    public object? DiagnosticAtCursor() => Call<object?>("DiagnosticAtCursor", [])!;
    public object? DiagnosticAtPoint(double x, double y) => Call<object?>("DiagnosticAtPoint", [x, y])!;
    public object? ExpandLineSelection(params object?[] arguments) => Call<object?>("ExpandLineSelection", arguments)!;
    public object? FindNext() => Call<object?>("FindNext", [])!;
    public object? FindPrevious() => Call<object?>("FindPrevious", [])!;
    public object? GetCursors(params object?[] arguments) => Call<object?>("GetCursors", arguments)!;
    public object? GetLineAtCursor() => Call<object?>("GetLineAtCursor", [])!;
    public object? GetWordRangeAtCursor() => Call<object?>("GetWordRangeAtCursor", [])!;
    public object? GoToLine(double line, object? arg2, object? arg3, bool focus) => Call<object?>("GoToLine", [line, arg2, arg3, focus])!;
    public object? GroupUndoWithPrevious() => Call<object?>("GroupUndoWithPrevious", [])!;
    public object? InsertCursorsAtLineEnds(params object?[] arguments) => Call<object?>("InsertCursorsAtLineEnds", arguments)!;
    public object? InsertText(string arg1) => Call<object?>("InsertText", [arg1])!;
    public object? IsFocused() => Call<object?>("IsFocused", [])!;
    public object? MoveToNextOccurrence(params object?[] arguments) => Call<object?>("MoveToNextOccurrence", arguments)!;
    public object? OpenFind() => Call<object?>("OpenFind", [])!;
    public object? PointAtPosition(double arg1) => Call<object?>("PointAtPosition", [arg1])!;
    public object? PositionAtPoint(double arg1, double arg2) => Call<object?>("PositionAtPoint", [arg1, arg2])!;
    public object? Redo() => Call<object?>("Redo", [])!;
    public object? ReleaseFocus(bool arg1) => Call<object?>("ReleaseFocus", [arg1])!;
    public object? RemoveSecondaryCursors(params object?[] arguments) => Call<object?>("RemoveSecondaryCursors", arguments)!;
    public object? ReplaceRange(double arg1, double arg2, string arg3) => Call<object?>("ReplaceRange", [arg1, arg2, arg3])!;
    public object? RunCommand(string arg1) => Call<object?>("RunCommand", [arg1])!;
    public object? SelectAll() => Call<object?>("SelectAll", [])!;
    public object? SelectAllOccurrences(params object?[] arguments) => Call<object?>("SelectAllOccurrences", arguments)!;
    public object? SetCursors(params object?[] arguments) => Call<object?>("SetCursors", arguments)!;
    public object? SetDiagnostics() => Call<object?>("SetDiagnostics", [])!;
    public object? SetEditorFont(string arg1) => Call<object?>("SetEditorFont", [arg1])!;
    public object? SetEditorLanguage(string language) => Call<object?>("SetEditorLanguage", [language])!;
    public object? SetEditorTheme(string theme_json) => Call<object?>("SetEditorTheme", [theme_json])!;
    public object? SetSelection(double arg1, double arg2) => Call<object?>("SetSelection", [arg1, arg2])!;
    public object? Undo() => Call<object?>("Undo", [])!;
}

public partial class TextButton : GuiButton
{
    protected internal TextButton(Handle handle) : base(handle) { }
    public TextButton() : base(Create("TextButton")) { }
    public TextButton(Instance? parent) : base(Create("TextButton")) => Parent = parent!;
    public object? ContentText
    {
        get => Get<object?>("ContentText")!;
        set => Set("ContentText", value);
    }
    public object? Font
    {
        get => Get<object?>("Font")!;
        set => Set("Font", value);
    }
    public object? FontFace
    {
        get => Get<object?>("FontFace")!;
        set => Set("FontFace", value);
    }
    public object? LineHeight
    {
        get => Get<object?>("LineHeight")!;
        set => Set("LineHeight", value);
    }
    public object? RichText
    {
        get => Get<object?>("RichText")!;
        set => Set("RichText", value);
    }
    public object? Text
    {
        get => Get<object?>("Text")!;
        set => Set("Text", value);
    }
    public object? TextBounds
    {
        get => Get<object?>("TextBounds")!;
        set => Set("TextBounds", value);
    }
    public object? TextColor3
    {
        get => Get<object?>("TextColor3")!;
        set => Set("TextColor3", value);
    }
    public object? TextPadding
    {
        get => Get<object?>("TextPadding")!;
        set => Set("TextPadding", value);
    }
    public object? TextScaled
    {
        get => Get<object?>("TextScaled")!;
        set => Set("TextScaled", value);
    }
    public object? TextSize
    {
        get => Get<object?>("TextSize")!;
        set => Set("TextSize", value);
    }
    public object? TextStrokeColor3
    {
        get => Get<object?>("TextStrokeColor3")!;
        set => Set("TextStrokeColor3", value);
    }
    public object? TextStrokeThickness
    {
        get => Get<object?>("TextStrokeThickness")!;
        set => Set("TextStrokeThickness", value);
    }
    public object? TextStrokeTransparency
    {
        get => Get<object?>("TextStrokeTransparency")!;
        set => Set("TextStrokeTransparency", value);
    }
    public object? TextTransparency
    {
        get => Get<object?>("TextTransparency")!;
        set => Set("TextTransparency", value);
    }
    public object? TextWrapped
    {
        get => Get<object?>("TextWrapped")!;
        set => Set("TextWrapped", value);
    }
    public object? TextXAlignment
    {
        get => Get<object?>("TextXAlignment")!;
        set => Set("TextXAlignment", value);
    }
    public object? TextYAlignment
    {
        get => Get<object?>("TextYAlignment")!;
        set => Set("TextYAlignment", value);
    }
}

public partial class TextChatService : Service
{
    protected internal TextChatService(Handle handle) : base(handle) { }
    public object? ChannelTabsConfiguration
    {
        get => Get<object?>("ChannelTabsConfiguration")!;
        set => Set("ChannelTabsConfiguration", value);
    }
    public object? ChatInputBarConfiguration
    {
        get => Get<object?>("ChatInputBarConfiguration")!;
        set => Set("ChatInputBarConfiguration", value);
    }
    public bool ChatTranslationEnabled
    {
        get => Get<bool>("ChatTranslationEnabled")!;
        set => Set("ChatTranslationEnabled", value);
    }
    public object? ChatWindowConfiguration
    {
        get => Get<object?>("ChatWindowConfiguration")!;
        set => Set("ChatWindowConfiguration", value);
    }
    public bool CreateDefaultCommands
    {
        get => Get<bool>("CreateDefaultCommands")!;
        set => Set("CreateDefaultCommands", value);
    }
    public bool CreateDefaultTextChannels
    {
        get => Get<bool>("CreateDefaultTextChannels")!;
        set => Set("CreateDefaultTextChannels", value);
    }
    public Task<bool> CanUserChatAsync(double userId) => CallAsync<bool>("CanUserChatAsync", [userId]);
    public Task<bool> CanUsersChatAsync(double senderUserId, double recipientUserId) => CallAsync<bool>("CanUsersChatAsync", [senderUserId, recipientUserId]);
    public Task<object?> CanUsersDirectChatAsync() => CallAsync<object?>("CanUsersDirectChatAsync", []);
    public object? DisplayBubble() => Call<object?>("DisplayBubble", [])!;
    public Task<object?> GetChatGroupsAsync() => CallAsync<object?>("GetChatGroupsAsync", []);
}

public partial class TextLabel : GuiObject
{
    protected internal TextLabel(Handle handle) : base(handle) { }
    public TextLabel() : base(Create("TextLabel")) { }
    public TextLabel(Instance? parent) : base(Create("TextLabel")) => Parent = parent!;
    public string ContentText
    {
        get => Get<string>("ContentText")!;
        set => Set("ContentText", value);
    }
    public string Font
    {
        get => Get<string>("Font")!;
        set => Set("Font", value);
    }
    public object? FontFace
    {
        get => Get<object?>("FontFace")!;
        set => Set("FontFace", value);
    }
    public object? FontSize
    {
        get => Get<object?>("FontSize")!;
        set => Set("FontSize", value);
    }
    public double LineHeight
    {
        get => Get<double>("LineHeight")!;
        set => Set("LineHeight", value);
    }
    public string LocalizationMatchIdentifier
    {
        get => Get<string>("LocalizationMatchIdentifier")!;
        set => Set("LocalizationMatchIdentifier", value);
    }
    public string LocalizationMatchedSourceText
    {
        get => Get<string>("LocalizationMatchedSourceText")!;
        set => Set("LocalizationMatchedSourceText", value);
    }
    public double MaxVisibleGraphemes
    {
        get => Get<double>("MaxVisibleGraphemes")!;
        set => Set("MaxVisibleGraphemes", value);
    }
    public string OpenTypeFeatures
    {
        get => Get<string>("OpenTypeFeatures")!;
        set => Set("OpenTypeFeatures", value);
    }
    public bool RichText
    {
        get => Get<bool>("RichText")!;
        set => Set("RichText", value);
    }
    public string Text
    {
        get => Get<string>("Text")!;
        set => Set("Text", value);
    }
    public Vector2 TextBounds
    {
        get => Get<Vector2>("TextBounds")!;
        set => Set("TextBounds", value);
    }
    public Color3 TextColor3
    {
        get => Get<Color3>("TextColor3")!;
        set => Set("TextColor3", value);
    }
    public Enum.TextDirection TextDirection
    {
        get => Get<Enum.TextDirection>("TextDirection")!;
        set => Set("TextDirection", value);
    }
    public double TextPadding
    {
        get => Get<double>("TextPadding")!;
        set => Set("TextPadding", value);
    }
    public bool TextScaled
    {
        get => Get<bool>("TextScaled")!;
        set => Set("TextScaled", value);
    }
    public double TextSize
    {
        get => Get<double>("TextSize")!;
        set => Set("TextSize", value);
    }
    public Color3 TextStrokeColor3
    {
        get => Get<Color3>("TextStrokeColor3")!;
        set => Set("TextStrokeColor3", value);
    }
    public double TextStrokeThickness
    {
        get => Get<double>("TextStrokeThickness")!;
        set => Set("TextStrokeThickness", value);
    }
    public double TextStrokeTransparency
    {
        get => Get<double>("TextStrokeTransparency")!;
        set => Set("TextStrokeTransparency", value);
    }
    public double TextTransparency
    {
        get => Get<double>("TextTransparency")!;
        set => Set("TextTransparency", value);
    }
    public Enum.TextTruncate TextTruncate
    {
        get => Get<Enum.TextTruncate>("TextTruncate")!;
        set => Set("TextTruncate", value);
    }
    public bool TextWrapped
    {
        get => Get<bool>("TextWrapped")!;
        set => Set("TextWrapped", value);
    }
    public string TextXAlignment
    {
        get => Get<string>("TextXAlignment")!;
        set => Set("TextXAlignment", value);
    }
    public string TextYAlignment
    {
        get => Get<string>("TextYAlignment")!;
        set => Set("TextYAlignment", value);
    }
    public bool TruncateAtEnd
    {
        get => Get<bool>("TruncateAtEnd")!;
        set => Set("TruncateAtEnd", value);
    }
}

public partial class TextService : Service
{
    protected internal TextService(Handle handle) : base(handle) { }
    public object? GetLineHeight(double text_size, string font_path) => Call<object?>("GetLineHeight", [text_size, font_path])!;
    public Task<object?> GetTextBoundsAsync() => CallAsync<object?>("GetTextBoundsAsync", []);
    public object? GetTextSize(string text, double text_size, object? item, Vector2 max_size) => Call<object?>("GetTextSize", [text, text_size, item, max_size])!;
    public object? GetTextWidth(string text, double text_size, string font_path) => Call<object?>("GetTextWidth", [text, text_size, font_path])!;
    public object? MeasureText(string text, double text_size, string font_path) => Call<object?>("MeasureText", [text, text_size, font_path])!;
}

public partial class Texture : Decal
{
    protected internal Texture(Handle handle) : base(handle) { }
    public Texture() : base(Create("Texture")) { }
    public Texture(Instance? parent) : base(Create("Texture")) => Parent = parent!;
    public new object? CastShadows
    {
        get => Get<object?>("CastShadows")!;
        set => Set("CastShadows", value);
    }
    public new object? Color3
    {
        get => Get<object?>("Color3")!;
        set => Set("Color3", value);
    }
    public new object? Culling
    {
        get => Get<object?>("Culling")!;
        set => Set("Culling", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public new object? OffsetStudsU
    {
        get => Get<object?>("OffsetStudsU")!;
        set => Set("OffsetStudsU", value);
    }
    public new object? OffsetStudsV
    {
        get => Get<object?>("OffsetStudsV")!;
        set => Set("OffsetStudsV", value);
    }
    public new object? ReceiveShadows
    {
        get => Get<object?>("ReceiveShadows")!;
        set => Set("ReceiveShadows", value);
    }
    public new object? Stretch
    {
        get => Get<object?>("Stretch")!;
        set => Set("Stretch", value);
    }
    public new object? StudsPerTileU
    {
        get => Get<object?>("StudsPerTileU")!;
        set => Set("StudsPerTileU", value);
    }
    public new object? StudsPerTileV
    {
        get => Get<object?>("StudsPerTileV")!;
        set => Set("StudsPerTileV", value);
    }
    public new object? Texture_
    {
        get => Get<object?>("Texture")!;
        set => Set("Texture", value);
    }
    public new object? Transparency
    {
        get => Get<object?>("Transparency")!;
        set => Set("Transparency", value);
    }
    public new object? ZOffset
    {
        get => Get<object?>("ZOffset")!;
        set => Set("ZOffset", value);
    }
}

public partial class ToneMappingEffect : LightingEffect
{
    protected internal ToneMappingEffect(Handle handle) : base(handle) { }
    public ToneMappingEffect() : base(Create("ToneMappingEffect")) { }
    public ToneMappingEffect(Instance? parent) : base(Create("ToneMappingEffect")) => Parent = parent!;
    public bool AutoPosition
    {
        get => Get<bool>("AutoPosition")!;
        set => Set("AutoPosition", value);
    }
    public double ColorBleeding
    {
        get => Get<double>("ColorBleeding")!;
        set => Set("ColorBleeding", value);
    }
    public double ContactDistance
    {
        get => Get<double>("ContactDistance")!;
        set => Set("ContactDistance", value);
    }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? DynamicResolutionEffect
    {
        get => Get<object?>("DynamicResolutionEffect")!;
        set => Set("DynamicResolutionEffect", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double ExposureCompensation
    {
        get => Get<double>("ExposureCompensation")!;
        set => Set("ExposureCompensation", value);
    }
    public double Feedback
    {
        get => Get<double>("Feedback")!;
        set => Set("Feedback", value);
    }
    public double FilterWidth
    {
        get => Get<double>("FilterWidth")!;
        set => Set("FilterWidth", value);
    }
    public object? FogEffect
    {
        get => Get<object?>("FogEffect")!;
        set => Set("FogEffect", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double LightCone
    {
        get => Get<double>("LightCone")!;
        set => Set("LightCone", value);
    }
    public double LodBias
    {
        get => Get<double>("LodBias")!;
        set => Set("LodBias", value);
    }
    public double MaxScale
    {
        get => Get<double>("MaxScale")!;
        set => Set("MaxScale", value);
    }
    public double MaximumOpacity
    {
        get => Get<double>("MaximumOpacity")!;
        set => Set("MaximumOpacity", value);
    }
    public double MinScale
    {
        get => Get<double>("MinScale")!;
        set => Set("MinScale", value);
    }
    public double Mode
    {
        get => Get<double>("Mode")!;
        set => Set("Mode", value);
    }
    public double NearPlane
    {
        get => Get<double>("NearPlane")!;
        set => Set("NearPlane", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double RayCount
    {
        get => Get<double>("RayCount")!;
        set => Set("RayCount", value);
    }
    public object? ReflectionProbeEffect
    {
        get => Get<object?>("ReflectionProbeEffect")!;
        set => Set("ReflectionProbeEffect", value);
    }
    public double Resolution
    {
        get => Get<double>("Resolution")!;
        set => Set("Resolution", value);
    }
    public object? SSGIEffect
    {
        get => Get<object?>("SSGIEffect")!;
        set => Set("SSGIEffect", value);
    }
    public object? ScreenSpaceConeTracingEffect
    {
        get => Get<object?>("ScreenSpaceConeTracingEffect")!;
        set => Set("ScreenSpaceConeTracingEffect", value);
    }
    public double ShadowDistance
    {
        get => Get<double>("ShadowDistance")!;
        set => Set("ShadowDistance", value);
    }
    public double Sharpness
    {
        get => Get<double>("Sharpness")!;
        set => Set("Sharpness", value);
    }
    public double Temperature
    {
        get => Get<double>("Temperature")!;
        set => Set("Temperature", value);
    }
    public object? TemporalAntiAliasingEffect
    {
        get => Get<object?>("TemporalAntiAliasingEffect")!;
        set => Set("TemporalAntiAliasingEffect", value);
    }
    public double Tint
    {
        get => Get<double>("Tint")!;
        set => Set("Tint", value);
    }
    public object? ToneMappingEffect_
    {
        get => Get<object?>("ToneMappingEffect")!;
        set => Set("ToneMappingEffect", value);
    }
    public double UpdateInterval
    {
        get => Get<double>("UpdateInterval")!;
        set => Set("UpdateInterval", value);
    }
    public double Upscaling
    {
        get => Get<double>("Upscaling")!;
        set => Set("Upscaling", value);
    }
    public double VisibilitySteps
    {
        get => Get<double>("VisibilitySteps")!;
        set => Set("VisibilitySteps", value);
    }
}

public partial class Tool : Instance
{
    protected internal Tool(Handle handle) : base(handle) { }
    public Tool() : base(Create("Tool")) { }
    public Tool(Instance? parent) : base(Create("Tool")) => Parent = parent!;
    public bool CanBeDropped
    {
        get => Get<bool>("CanBeDropped")!;
        set => Set("CanBeDropped", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public CFrame Grip
    {
        get => Get<CFrame>("Grip")!;
        set => Set("Grip", value);
    }
    public bool ManualActivationOnly
    {
        get => Get<bool>("ManualActivationOnly")!;
        set => Set("ManualActivationOnly", value);
    }
    public bool RequiresHandle
    {
        get => Get<bool>("RequiresHandle")!;
        set => Set("RequiresHandle", value);
    }
    public string TextureId
    {
        get => Get<string>("TextureId")!;
        set => Set("TextureId", value);
    }
    public string ToolTip
    {
        get => Get<string>("ToolTip")!;
        set => Set("ToolTip", value);
    }
    public Signal Activated
    {
        get => Get<Signal>("Activated")!;
    }
    public Signal Deactivated
    {
        get => Get<Signal>("Deactivated")!;
    }
    public Signal Equipped
    {
        get => Get<Signal>("Equipped")!;
    }
    public Signal Unequipped
    {
        get => Get<Signal>("Unequipped")!;
    }
    public object? Activate() => Call<object?>("Activate", [])!;
    public object? Deactivate() => Call<object?>("Deactivate", [])!;
}

public partial class Torque2D : Constraint2D
{
    protected internal Torque2D(Handle handle) : base(handle) { }
    public Torque2D() : base(Create("Torque2D")) { }
    public Torque2D(Instance? parent) : base(Create("Torque2D")) => Parent = parent!;
}

public partial class Trail : Instance
{
    protected internal Trail(Handle handle) : base(handle) { }
    public Trail() : base(Create("Trail")) { }
    public Trail(Instance? parent) : base(Create("Trail")) => Parent = parent!;
    public object? Attachment0
    {
        get => Get<object?>("Attachment0")!;
        set => Set("Attachment0", value);
    }
    public object? Attachment1
    {
        get => Get<object?>("Attachment1")!;
        set => Set("Attachment1", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public ColorSequence Color
    {
        get => Get<ColorSequence>("Color")!;
        set => Set("Color", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FaceCamera
    {
        get => Get<bool>("FaceCamera")!;
        set => Set("FaceCamera", value);
    }
    public double Lifetime
    {
        get => Get<double>("Lifetime")!;
        set => Set("Lifetime", value);
    }
    public double LightEmission
    {
        get => Get<double>("LightEmission")!;
        set => Set("LightEmission", value);
    }
    public double LightInfluence
    {
        get => Get<double>("LightInfluence")!;
        set => Set("LightInfluence", value);
    }
    public double LocalTransparencyModifier
    {
        get => Get<double>("LocalTransparencyModifier")!;
        set => Set("LocalTransparencyModifier", value);
    }
    public double MaxLength
    {
        get => Get<double>("MaxLength")!;
        set => Set("MaxLength", value);
    }
    public double MinLength
    {
        get => Get<double>("MinLength")!;
        set => Set("MinLength", value);
    }
    public string Texture
    {
        get => Get<string>("Texture")!;
        set => Set("Texture", value);
    }
    public string TextureContent
    {
        get => Get<string>("TextureContent")!;
        set => Set("TextureContent", value);
    }
    public double TextureLength
    {
        get => Get<double>("TextureLength")!;
        set => Set("TextureLength", value);
    }
    public object? TextureMode
    {
        get => Get<object?>("TextureMode")!;
        set => Set("TextureMode", value);
    }
    public NumberSequence Transparency
    {
        get => Get<NumberSequence>("Transparency")!;
        set => Set("Transparency", value);
    }
    public NumberSequence WidthScale
    {
        get => Get<NumberSequence>("WidthScale")!;
        set => Set("WidthScale", value);
    }
    public object? Clear(params object?[] arguments) => Call<object?>("Clear", arguments)!;
}

public partial class TremoloSoundEffect : SoundEffect
{
    protected internal TremoloSoundEffect(Handle handle) : base(handle) { }
    public TremoloSoundEffect() : base(Create("TremoloSoundEffect")) { }
    public TremoloSoundEffect(Instance? parent) : base(Create("TremoloSoundEffect")) => Parent = parent!;
}

public partial class Trigger2D : WorldObject2D
{
    protected internal Trigger2D(Handle handle) : base(handle) { }
    public Trigger2D() : base(Create("Trigger2D")) { }
    public Trigger2D(Instance? parent) : base(Create("Trigger2D")) => Parent = parent!;
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool IsBall
    {
        get => Get<bool>("IsBall")!;
        set => Set("IsBall", value);
    }
    public Signal TouchEnded
    {
        get => Get<Signal>("TouchEnded")!;
    }
    public Signal Touched
    {
        get => Get<Signal>("Touched")!;
    }
    public object? GetTouchingParts(params object?[] arguments) => Call<object?>("GetTouchingParts", arguments)!;
}

public partial class Tween : Instance
{
    protected internal Tween(Handle handle) : base(handle) { }
    public double Duration
    {
        get => Get<double>("Duration")!;
        set => Set("Duration", value);
    }
    public new object? Parent
    {
        get => Get<object?>("Parent")!;
        set => Set("Parent", value);
    }
    public object? PlaybackState
    {
        get => Get<object?>("PlaybackState")!;
        set => Set("PlaybackState", value);
    }
    public double TimePosition
    {
        get => Get<double>("TimePosition")!;
        set => Set("TimePosition", value);
    }
    public Signal Completed
    {
        get => Get<Signal>("Completed")!;
    }
    public void Cancel() => Call("Cancel", []);
    public void Pause() => Call("Pause", []);
    public void Play() => Call("Play", []);
}

public partial class TweenService : Service
{
    protected internal TweenService(Handle handle) : base(handle) { }
    public Tween Create(Instance target, TweenInfo tweenInfo, LuaTable goals) => Call<Tween>("Create", [target, tweenInfo, goals])!;
    public double GetValue(double alpha, Enum.EasingStyle easingStyle, Enum.EasingDirection easingDirection) => Call<double>("GetValue", [alpha, easingStyle, easingDirection])!;
    /// <summary>Returns the smoothed value and updated velocity.</summary>
    public (double, double) SmoothDamp(double current, double target, double velocity, double smoothTime, double? maxSpeed, double deltaTime) => Call<(double, double)>("SmoothDamp", [current, target, velocity, smoothTime, maxSpeed, deltaTime])!;
}

public partial class UIAspectRatioConstraint : Instance
{
    protected internal UIAspectRatioConstraint(Handle handle) : base(handle) { }
    public UIAspectRatioConstraint() : base(Create("UIAspectRatioConstraint")) { }
    public UIAspectRatioConstraint(Instance? parent) : base(Create("UIAspectRatioConstraint")) => Parent = parent!;
    public double AspectRatio
    {
        get => Get<double>("AspectRatio")!;
        set => Set("AspectRatio", value);
    }
    public object? AspectType
    {
        get => Get<object?>("AspectType")!;
        set => Set("AspectType", value);
    }
    public object? DominantAxis
    {
        get => Get<object?>("DominantAxis")!;
        set => Set("DominantAxis", value);
    }
}

public partial class UIBackdrop : Instance
{
    protected internal UIBackdrop(Handle handle) : base(handle) { }
    public UIBackdrop() : base(Create("UIBackdrop")) { }
    public UIBackdrop(Instance? parent) : base(Create("UIBackdrop")) => Parent = parent!;
    public double BlurRadius
    {
        get => Get<double>("BlurRadius")!;
        set => Set("BlurRadius", value);
    }
    public double Brightness
    {
        get => Get<double>("Brightness")!;
        set => Set("Brightness", value);
    }
    public double Contrast
    {
        get => Get<double>("Contrast")!;
        set => Set("Contrast", value);
    }
    public double Displacement
    {
        get => Get<double>("Displacement")!;
        set => Set("Displacement", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Exponent
    {
        get => Get<double>("Exponent")!;
        set => Set("Exponent", value);
    }
    public bool Glass
    {
        get => Get<bool>("Glass")!;
        set => Set("Glass", value);
    }
    public double HueShift
    {
        get => Get<double>("HueShift")!;
        set => Set("HueShift", value);
    }
    public double Morphology
    {
        get => Get<double>("Morphology")!;
        set => Set("Morphology", value);
    }
    public UDim2 Offset
    {
        get => Get<UDim2>("Offset")!;
        set => Set("Offset", value);
    }
    public Vector2 Parallax
    {
        get => Get<Vector2>("Parallax")!;
        set => Set("Parallax", value);
    }
    public double Pixelate
    {
        get => Get<double>("Pixelate")!;
        set => Set("Pixelate", value);
    }
    public bool Sample3DViewport
    {
        get => Get<bool>("Sample3DViewport")!;
        set => Set("Sample3DViewport", value);
    }
    public double Saturation
    {
        get => Get<double>("Saturation")!;
        set => Set("Saturation", value);
    }
    public Color3 TintColor3
    {
        get => Get<Color3>("TintColor3")!;
        set => Set("TintColor3", value);
    }
    public double TintTransparency
    {
        get => Get<double>("TintTransparency")!;
        set => Set("TintTransparency", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double Zoom
    {
        get => Get<double>("Zoom")!;
        set => Set("Zoom", value);
    }
}

public partial class UIBase : Instance
{
    protected internal UIBase(Handle handle) : base(handle) { }
}

public partial class UIComponent : UIBase
{
    protected internal UIComponent(Handle handle) : base(handle) { }
}

public partial class UICorner : Instance
{
    protected internal UICorner(Handle handle) : base(handle) { }
    public UICorner() : base(Create("UICorner")) { }
    public UICorner(Instance? parent) : base(Create("UICorner")) => Parent = parent!;
    public UDim BottomLeftRadius
    {
        get => Get<UDim>("BottomLeftRadius")!;
        set => Set("BottomLeftRadius", value);
    }
    public UDim BottomRightRadius
    {
        get => Get<UDim>("BottomRightRadius")!;
        set => Set("BottomRightRadius", value);
    }
    public UDim CornerRadius
    {
        get => Get<UDim>("CornerRadius")!;
        set => Set("CornerRadius", value);
    }
    public UDim TopLeftRadius
    {
        get => Get<UDim>("TopLeftRadius")!;
        set => Set("TopLeftRadius", value);
    }
    public UDim TopRightRadius
    {
        get => Get<UDim>("TopRightRadius")!;
        set => Set("TopRightRadius", value);
    }
}

public partial class UIDragDetector : Instance
{
    protected internal UIDragDetector(Handle handle) : base(handle) { }
    public UIDragDetector() : base(Create("UIDragDetector")) { }
    public UIDragDetector(Instance? parent) : base(Create("UIDragDetector")) => Parent = parent!;
    public Vector2 DragAxis
    {
        get => Get<Vector2>("DragAxis")!;
        set => Set("DragAxis", value);
    }
    public object? DragStyle
    {
        get => Get<object?>("DragStyle")!;
        set => Set("DragStyle", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double MaxDragAngle
    {
        get => Get<double>("MaxDragAngle")!;
        set => Set("MaxDragAngle", value);
    }
    public UDim2 MaxDragTranslation
    {
        get => Get<UDim2>("MaxDragTranslation")!;
        set => Set("MaxDragTranslation", value);
    }
    public double MinDragAngle
    {
        get => Get<double>("MinDragAngle")!;
        set => Set("MinDragAngle", value);
    }
    public UDim2 MinDragTranslation
    {
        get => Get<UDim2>("MinDragTranslation")!;
        set => Set("MinDragTranslation", value);
    }
    public object? ResponseStyle
    {
        get => Get<object?>("ResponseStyle")!;
        set => Set("ResponseStyle", value);
    }
    public Signal DragContinue
    {
        get => Get<Signal>("DragContinue")!;
    }
    public Signal DragEnd
    {
        get => Get<Signal>("DragEnd")!;
    }
    public Signal DragStart
    {
        get => Get<Signal>("DragStart")!;
    }
}

public partial class UIFlexItem : UIComponent
{
    protected internal UIFlexItem(Handle handle) : base(handle) { }
    public UIFlexItem() : base(Create("UIFlexItem")) { }
    public UIFlexItem(Instance? parent) : base(Create("UIFlexItem")) => Parent = parent!;
    public object? FlexMode
    {
        get => Get<object?>("FlexMode")!;
        set => Set("FlexMode", value);
    }
    public double GrowRatio
    {
        get => Get<double>("GrowRatio")!;
        set => Set("GrowRatio", value);
    }
    public object? ItemLineAlignment
    {
        get => Get<object?>("ItemLineAlignment")!;
        set => Set("ItemLineAlignment", value);
    }
    public double ShrinkRatio
    {
        get => Get<double>("ShrinkRatio")!;
        set => Set("ShrinkRatio", value);
    }
}

public partial class UIGradient : Instance
{
    protected internal UIGradient(Handle handle) : base(handle) { }
    public UIGradient() : base(Create("UIGradient")) { }
    public UIGradient(Instance? parent) : base(Create("UIGradient")) => Parent = parent!;
    public ColorSequence Color
    {
        get => Get<ColorSequence>("Color")!;
        set => Set("Color", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public Vector2 Offset
    {
        get => Get<Vector2>("Offset")!;
        set => Set("Offset", value);
    }
    public double Rotation
    {
        get => Get<double>("Rotation")!;
        set => Set("Rotation", value);
    }
    public Enum.GradientTileMode TileMode
    {
        get => Get<Enum.GradientTileMode>("TileMode")!;
        set => Set("TileMode", value);
    }
    public NumberSequence Transparency
    {
        get => Get<NumberSequence>("Transparency")!;
        set => Set("Transparency", value);
    }
    public Enum.GradientType Type
    {
        get => Get<Enum.GradientType>("Type")!;
        set => Set("Type", value);
    }
}

public partial class UIGridLayout : Instance
{
    protected internal UIGridLayout(Handle handle) : base(handle) { }
    public UIGridLayout() : base(Create("UIGridLayout")) { }
    public UIGridLayout(Instance? parent) : base(Create("UIGridLayout")) => Parent = parent!;
    public Vector2 AbsoluteCellCount
    {
        get => Get<Vector2>("AbsoluteCellCount")!;
        set => Set("AbsoluteCellCount", value);
    }
    public Vector2 AbsoluteCellSize
    {
        get => Get<Vector2>("AbsoluteCellSize")!;
        set => Set("AbsoluteCellSize", value);
    }
    public Vector2 AbsoluteContentSize
    {
        get => Get<Vector2>("AbsoluteContentSize")!;
        set => Set("AbsoluteContentSize", value);
    }
    public UDim2 CellPadding
    {
        get => Get<UDim2>("CellPadding")!;
        set => Set("CellPadding", value);
    }
    public UDim2 CellSize
    {
        get => Get<UDim2>("CellSize")!;
        set => Set("CellSize", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? FillDirection
    {
        get => Get<object?>("FillDirection")!;
        set => Set("FillDirection", value);
    }
    public double FillDirectionMaxCells
    {
        get => Get<double>("FillDirectionMaxCells")!;
        set => Set("FillDirectionMaxCells", value);
    }
    public object? HorizontalAlignment
    {
        get => Get<object?>("HorizontalAlignment")!;
        set => Set("HorizontalAlignment", value);
    }
    public bool IgnoreInvisible
    {
        get => Get<bool>("IgnoreInvisible")!;
        set => Set("IgnoreInvisible", value);
    }
    public object? SortOrder
    {
        get => Get<object?>("SortOrder")!;
        set => Set("SortOrder", value);
    }
    public object? StartCorner
    {
        get => Get<object?>("StartCorner")!;
        set => Set("StartCorner", value);
    }
    public object? VerticalAlignment
    {
        get => Get<object?>("VerticalAlignment")!;
        set => Set("VerticalAlignment", value);
    }
}

public partial class UIListLayout : Instance
{
    protected internal UIListLayout(Handle handle) : base(handle) { }
    public UIListLayout() : base(Create("UIListLayout")) { }
    public UIListLayout(Instance? parent) : base(Create("UIListLayout")) => Parent = parent!;
    public Vector2 AbsoluteContentSize
    {
        get => Get<Vector2>("AbsoluteContentSize")!;
        set => Set("AbsoluteContentSize", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? FillDirection
    {
        get => Get<object?>("FillDirection")!;
        set => Set("FillDirection", value);
    }
    public object? HorizontalAlignment
    {
        get => Get<object?>("HorizontalAlignment")!;
        set => Set("HorizontalAlignment", value);
    }
    public object? HorizontalFlex
    {
        get => Get<object?>("HorizontalFlex")!;
        set => Set("HorizontalFlex", value);
    }
    public bool IgnoreInvisible
    {
        get => Get<bool>("IgnoreInvisible")!;
        set => Set("IgnoreInvisible", value);
    }
    public object? ItemLineAlignment
    {
        get => Get<object?>("ItemLineAlignment")!;
        set => Set("ItemLineAlignment", value);
    }
    public UDim LinePadding
    {
        get => Get<UDim>("LinePadding")!;
        set => Set("LinePadding", value);
    }
    public double MaxItemsPerLine
    {
        get => Get<double>("MaxItemsPerLine")!;
        set => Set("MaxItemsPerLine", value);
    }
    public UDim Padding
    {
        get => Get<UDim>("Padding")!;
        set => Set("Padding", value);
    }
    public UDim PaddingBottom
    {
        get => Get<UDim>("PaddingBottom")!;
        set => Set("PaddingBottom", value);
    }
    public UDim PaddingLeft
    {
        get => Get<UDim>("PaddingLeft")!;
        set => Set("PaddingLeft", value);
    }
    public UDim PaddingRight
    {
        get => Get<UDim>("PaddingRight")!;
        set => Set("PaddingRight", value);
    }
    public UDim PaddingTop
    {
        get => Get<UDim>("PaddingTop")!;
        set => Set("PaddingTop", value);
    }
    public object? PositionCallback
    {
        get => Get<object?>("PositionCallback")!;
        set => Set("PositionCallback", value);
    }
    public bool Reverse
    {
        get => Get<bool>("Reverse")!;
        set => Set("Reverse", value);
    }
    public object? SortOrder
    {
        get => Get<object?>("SortOrder")!;
        set => Set("SortOrder", value);
    }
    public object? VerticalAlignment
    {
        get => Get<object?>("VerticalAlignment")!;
        set => Set("VerticalAlignment", value);
    }
    public object? VerticalFlex
    {
        get => Get<object?>("VerticalFlex")!;
        set => Set("VerticalFlex", value);
    }
    public bool Wraps
    {
        get => Get<bool>("Wraps")!;
        set => Set("Wraps", value);
    }
}

public partial class UIMagnifier : Instance
{
    protected internal UIMagnifier(Handle handle) : base(handle) { }
    public UIMagnifier() : base(Create("UIMagnifier")) { }
    public UIMagnifier(Instance? parent) : base(Create("UIMagnifier")) => Parent = parent!;
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Inset
    {
        get => Get<double>("Inset")!;
        set => Set("Inset", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double Zoom
    {
        get => Get<double>("Zoom")!;
        set => Set("Zoom", value);
    }
}

public partial class UIMotionBlur : Instance
{
    protected internal UIMotionBlur(Handle handle) : base(handle) { }
    public UIMotionBlur() : base(Create("UIMotionBlur")) { }
    public UIMotionBlur(Instance? parent) : base(Create("UIMotionBlur")) => Parent = parent!;
    public double Angle
    {
        get => Get<double>("Angle")!;
        set => Set("Angle", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public UDim Length
    {
        get => Get<UDim>("Length")!;
        set => Set("Length", value);
    }
}

public partial class UIPadding : Instance
{
    protected internal UIPadding(Handle handle) : base(handle) { }
    public UIPadding() : base(Create("UIPadding")) { }
    public UIPadding(Instance? parent) : base(Create("UIPadding")) => Parent = parent!;
    public UDim PaddingBottom
    {
        get => Get<UDim>("PaddingBottom")!;
        set => Set("PaddingBottom", value);
    }
    public UDim PaddingLeft
    {
        get => Get<UDim>("PaddingLeft")!;
        set => Set("PaddingLeft", value);
    }
    public UDim PaddingRight
    {
        get => Get<UDim>("PaddingRight")!;
        set => Set("PaddingRight", value);
    }
    public UDim PaddingTop
    {
        get => Get<UDim>("PaddingTop")!;
        set => Set("PaddingTop", value);
    }
}

public partial class UIScaleDetector : Instance
{
    protected internal UIScaleDetector(Handle handle) : base(handle) { }
    public UIScaleDetector() : base(Create("UIScaleDetector")) { }
    public UIScaleDetector(Instance? parent) : base(Create("UIScaleDetector")) => Parent = parent!;
    public double EdgeThickness
    {
        get => Get<double>("EdgeThickness")!;
        set => Set("EdgeThickness", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool KeepAspectRatio
    {
        get => Get<bool>("KeepAspectRatio")!;
        set => Set("KeepAspectRatio", value);
    }
    public Vector2 MaxSize
    {
        get => Get<Vector2>("MaxSize")!;
        set => Set("MaxSize", value);
    }
    public Vector2 MinSize
    {
        get => Get<Vector2>("MinSize")!;
        set => Set("MinSize", value);
    }
    public object? ResponseStyle
    {
        get => Get<object?>("ResponseStyle")!;
        set => Set("ResponseStyle", value);
    }
    public bool ScaleFromCenter
    {
        get => Get<bool>("ScaleFromCenter")!;
        set => Set("ScaleFromCenter", value);
    }
    public object? ScaleStyle
    {
        get => Get<object?>("ScaleStyle")!;
        set => Set("ScaleStyle", value);
    }
    public Signal ScaleContinue
    {
        get => Get<Signal>("ScaleContinue")!;
    }
    public Signal ScaleEnd
    {
        get => Get<Signal>("ScaleEnd")!;
    }
    public Signal ScaleStart
    {
        get => Get<Signal>("ScaleStart")!;
    }
}

public partial class UIShader : Instance
{
    protected internal UIShader(Handle handle) : base(handle) { }
    public UIShader() : base(Create("UIShader")) { }
    public UIShader(Instance? parent) : base(Create("UIShader")) => Parent = parent!;
    public bool Compiled
    {
        get => Get<bool>("Compiled")!;
        set => Set("Compiled", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public bool FullContentSampling
    {
        get => Get<bool>("FullContentSampling")!;
        set => Set("FullContentSampling", value);
    }
    public string LastError
    {
        get => Get<string>("LastError")!;
        set => Set("LastError", value);
    }
    public double ResolutionScale
    {
        get => Get<double>("ResolutionScale")!;
        set => Set("ResolutionScale", value);
    }
    public double SampleRadius
    {
        get => Get<double>("SampleRadius")!;
        set => Set("SampleRadius", value);
    }
    public string Source
    {
        get => Get<string>("Source")!;
        set => Set("Source", value);
    }
    public object? GetUniform(params object?[] arguments) => Call<object?>("GetUniform", arguments)!;
    public object? GetUniforms(params object?[] arguments) => Call<object?>("GetUniforms", arguments)!;
    public object? RemoveUniform(params object?[] arguments) => Call<object?>("RemoveUniform", arguments)!;
    public object? SetUniform(params object?[] arguments) => Call<object?>("SetUniform", arguments)!;
}

public partial class UIShadow : Instance
{
    protected internal UIShadow(Handle handle) : base(handle) { }
    public UIShadow() : base(Create("UIShadow")) { }
    public UIShadow(Instance? parent) : base(Create("UIShadow")) => Parent = parent!;
    public UDim BlurRadius
    {
        get => Get<UDim>("BlurRadius")!;
        set => Set("BlurRadius", value);
    }
    public Color3 Color3
    {
        get => Get<Color3>("Color3")!;
        set => Set("Color3", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double Exponent
    {
        get => Get<double>("Exponent")!;
        set => Set("Exponent", value);
    }
    public UDim2 Offset
    {
        get => Get<UDim2>("Offset")!;
        set => Set("Offset", value);
    }
    public bool ShowForText
    {
        get => Get<bool>("ShowForText")!;
        set => Set("ShowForText", value);
    }
    public UDim2 Spread
    {
        get => Get<UDim2>("Spread")!;
        set => Set("Spread", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
}

public partial class UISizeConstraint : Instance
{
    protected internal UISizeConstraint(Handle handle) : base(handle) { }
    public UISizeConstraint() : base(Create("UISizeConstraint")) { }
    public UISizeConstraint(Instance? parent) : base(Create("UISizeConstraint")) => Parent = parent!;
    public Vector2 MaxSize
    {
        get => Get<Vector2>("MaxSize")!;
        set => Set("MaxSize", value);
    }
    public Vector2 MinSize
    {
        get => Get<Vector2>("MinSize")!;
        set => Set("MinSize", value);
    }
}

public partial class UISquircle : Instance
{
    protected internal UISquircle(Handle handle) : base(handle) { }
    public UISquircle() : base(Create("UISquircle")) { }
    public UISquircle(Instance? parent) : base(Create("UISquircle")) => Parent = parent!;
    public UDim BottomLeftRadius
    {
        get => Get<UDim>("BottomLeftRadius")!;
        set => Set("BottomLeftRadius", value);
    }
    public UDim BottomRightRadius
    {
        get => Get<UDim>("BottomRightRadius")!;
        set => Set("BottomRightRadius", value);
    }
    public double Exponent
    {
        get => Get<double>("Exponent")!;
        set => Set("Exponent", value);
    }
    public UDim Radius
    {
        get => Get<UDim>("Radius")!;
        set => Set("Radius", value);
    }
    public UDim TopLeftRadius
    {
        get => Get<UDim>("TopLeftRadius")!;
        set => Set("TopLeftRadius", value);
    }
    public UDim TopRightRadius
    {
        get => Get<UDim>("TopRightRadius")!;
        set => Set("TopRightRadius", value);
    }
}

public partial class UIStroke : Instance
{
    protected internal UIStroke(Handle handle) : base(handle) { }
    public UIStroke() : base(Create("UIStroke")) { }
    public UIStroke(Instance? parent) : base(Create("UIStroke")) => Parent = parent!;
    public object? ApplyStrokeMode
    {
        get => Get<object?>("ApplyStrokeMode")!;
        set => Set("ApplyStrokeMode", value);
    }
    public UDim BorderOffset
    {
        get => Get<UDim>("BorderOffset")!;
        set => Set("BorderOffset", value);
    }
    public Enum.BorderStrokePosition BorderStrokePosition
    {
        get => Get<Enum.BorderStrokePosition>("BorderStrokePosition")!;
        set => Set("BorderStrokePosition", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public Enum.LineJoinMode LineJoinMode
    {
        get => Get<Enum.LineJoinMode>("LineJoinMode")!;
        set => Set("LineJoinMode", value);
    }
    public Enum.StrokeSizingMode StrokeSizingMode
    {
        get => Get<Enum.StrokeSizingMode>("StrokeSizingMode")!;
        set => Set("StrokeSizingMode", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public double Transparency
    {
        get => Get<double>("Transparency")!;
        set => Set("Transparency", value);
    }
    public double ZIndex
    {
        get => Get<double>("ZIndex")!;
        set => Set("ZIndex", value);
    }
}

public partial class UnionOperation : PartOperation
{
    protected internal UnionOperation(Handle handle) : base(handle) { }
}

public partial class UniversalConstraint : Constraint
{
    protected internal UniversalConstraint(Handle handle) : base(handle) { }
    public UniversalConstraint() : base(Create("UniversalConstraint")) { }
    public UniversalConstraint(Instance? parent) : base(Create("UniversalConstraint")) => Parent = parent!;
    public new object? Active
    {
        get => Get<object?>("Active")!;
        set => Set("Active", value);
    }
    public bool AngularLimitsEnabled
    {
        get => Get<bool>("AngularLimitsEnabled")!;
        set => Set("AngularLimitsEnabled", value);
    }
    public double CurrentPosition
    {
        get => Get<double>("CurrentPosition")!;
        set => Set("CurrentPosition", value);
    }
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Length
    {
        get => Get<object?>("Length")!;
        set => Set("Length", value);
    }
    public bool LimitsEnabled
    {
        get => Get<bool>("LimitsEnabled")!;
        set => Set("LimitsEnabled", value);
    }
    public double LowerAngle
    {
        get => Get<double>("LowerAngle")!;
        set => Set("LowerAngle", value);
    }
    public double LowerLimit
    {
        get => Get<double>("LowerLimit")!;
        set => Set("LowerLimit", value);
    }
    public double MaxAngle
    {
        get => Get<double>("MaxAngle")!;
        set => Set("MaxAngle", value);
    }
    public double Radius
    {
        get => Get<double>("Radius")!;
        set => Set("Radius", value);
    }
    public double Restitution
    {
        get => Get<double>("Restitution")!;
        set => Set("Restitution", value);
    }
    public double UpperAngle
    {
        get => Get<double>("UpperAngle")!;
        set => Set("UpperAngle", value);
    }
    public double UpperLimit
    {
        get => Get<double>("UpperLimit")!;
        set => Set("UpperLimit", value);
    }
}

public partial class UnreliableRemoteEvent : Instance
{
    protected internal UnreliableRemoteEvent(Handle handle) : base(handle) { }
    public UnreliableRemoteEvent() : base(Create("UnreliableRemoteEvent")) { }
    public UnreliableRemoteEvent(Instance? parent) : base(Create("UnreliableRemoteEvent")) => Parent = parent!;
    public object? RateLimit
    {
        get => Get<object?>("RateLimit")!;
        set => Set("RateLimit", value);
    }
    public Signal OnClientEvent
    {
        get => Get<Signal>("OnClientEvent")!;
    }
    public Signal OnServerEvent
    {
        get => Get<Signal>("OnServerEvent")!;
    }
    public object? FireAllClients(params object?[] arguments) => Call<object?>("FireAllClients", arguments)!;
    public object? FireClient(params object?[] arguments) => Call<object?>("FireClient", arguments)!;
    public object? FireServer(params object?[] arguments) => Call<object?>("FireServer", arguments)!;
}

public partial class UpdateService : Service
{
    protected internal UpdateService(Handle handle) : base(handle) { }
    public object? ApplyUpdate() => Call<object?>("ApplyUpdate", [])!;
    public object? FinishUpdateRestart() => Call<object?>("FinishUpdateRestart", [])!;
    public object? GetUpdateProgress() => Call<object?>("GetUpdateProgress", [])!;
    public object? IsUpdateAvailable(bool? arg1 = null) => Call<object?>("IsUpdateAvailable", [arg1])!;
}

public partial class UserInputService : Service
{
    protected internal UserInputService(Handle handle) : base(handle) { }
    public bool AccelerometerEnabled
    {
        get => Get<bool>("AccelerometerEnabled")!;
        set => Set("AccelerometerEnabled", value);
    }
    public bool GamepadEnabled
    {
        get => Get<bool>("GamepadEnabled")!;
        set => Set("GamepadEnabled", value);
    }
    public bool GyroscopeEnabled
    {
        get => Get<bool>("GyroscopeEnabled")!;
        set => Set("GyroscopeEnabled", value);
    }
    public bool KeyboardEnabled
    {
        get => Get<bool>("KeyboardEnabled")!;
        set => Set("KeyboardEnabled", value);
    }
    public object? MouseBehavior
    {
        get => Get<object?>("MouseBehavior")!;
        set => Set("MouseBehavior", value);
    }
    public double MouseDeltaSensitivity
    {
        get => Get<double>("MouseDeltaSensitivity")!;
        set => Set("MouseDeltaSensitivity", value);
    }
    public bool MouseEnabled
    {
        get => Get<bool>("MouseEnabled")!;
        set => Set("MouseEnabled", value);
    }
    public bool MouseIconEnabled
    {
        get => Get<bool>("MouseIconEnabled")!;
        set => Set("MouseIconEnabled", value);
    }
    public bool OnScreenKeyboardVisible
    {
        get => Get<bool>("OnScreenKeyboardVisible")!;
        set => Set("OnScreenKeyboardVisible", value);
    }
    public bool TouchEnabled
    {
        get => Get<bool>("TouchEnabled")!;
        set => Set("TouchEnabled", value);
    }
    public bool TouchScreenEnabled
    {
        get => Get<bool>("TouchScreenEnabled")!;
        set => Set("TouchScreenEnabled", value);
    }
    public bool VREnabled
    {
        get => Get<bool>("VREnabled")!;
        set => Set("VREnabled", value);
    }
    public Signal GamepadConnected
    {
        get => Get<Signal>("GamepadConnected")!;
    }
    public Signal GamepadDisconnected
    {
        get => Get<Signal>("GamepadDisconnected")!;
    }
    public Signal InputBegan
    {
        get => Get<Signal>("InputBegan")!;
    }
    public Signal InputChanged
    {
        get => Get<Signal>("InputChanged")!;
    }
    public Signal InputEnded
    {
        get => Get<Signal>("InputEnded")!;
    }
    public Signal TouchMoved
    {
        get => Get<Signal>("TouchMoved")!;
    }
    public object? GamepadSupports(object? arg1, Enum.KeyCode item) => Call<object?>("GamepadSupports", [arg1, item])!;
    public object? GetConnectedGamepads() => Call<object?>("GetConnectedGamepads", [])!;
    public object? GetFocusedTextBox() => Call<object?>("GetFocusedTextBox", [])!;
    public object? GetGamepadConnected() => Call<object?>("GetGamepadConnected", [])!;
    public object? GetGamepadState() => Call<object?>("GetGamepadState", [])!;
    public object? GetImageForKeyCode(Enum.KeyCode _) => Call<object?>("GetImageForKeyCode", [_])!;
    public object? GetKeysPressed() => Call<object?>("GetKeysPressed", [])!;
    public object? GetLastInputType() => Call<object?>("GetLastInputType", [])!;
    public object? GetMouse() => Call<object?>("GetMouse", [])!;
    public object? GetMouseButtonsPressed() => Call<object?>("GetMouseButtonsPressed", [])!;
    public object? GetMouseDelta() => Call<object?>("GetMouseDelta", [])!;
    public object? GetMouseLocation() => Call<object?>("GetMouseLocation", [])!;
    public object? GetNavigationGamepads() => Call<object?>("GetNavigationGamepads", [])!;
    public object? GetPlatform() => Call<object?>("GetPlatform", [])!;
    public object? GetStringForKeyCode(Enum.KeyCode item) => Call<object?>("GetStringForKeyCode", [item])!;
    public object? GetSupportedGamepadKeyCodes(object? arg1, Enum.KeyCode item) => Call<object?>("GetSupportedGamepadKeyCodes", [arg1, item])!;
    public object? GetTouches() => Call<object?>("GetTouches", [])!;
    public object? IsGamepadButtonDown(object? arg1, Enum.KeyCode item) => Call<object?>("IsGamepadButtonDown", [arg1, item])!;
    public object? IsKeyDown(object? item = null) => Call<object?>("IsKeyDown", [item])!;
    public object? IsMouseButtonPressed(Enum.UserInputType item) => Call<object?>("IsMouseButtonPressed", [item])!;
    public object? IsNavigationGamepad(object? arg1, bool arg2) => Call<object?>("IsNavigationGamepad", [arg1, arg2])!;
    public object? SetMouseCursor(string name) => Call<object?>("SetMouseCursor", [name])!;
    public object? SetMouseLocation(Vector2 position) => Call<object?>("SetMouseLocation", [position])!;
    public object? SetNavigationGamepad(object? arg1, bool arg2) => Call<object?>("SetNavigationGamepad", [arg1, arg2])!;
}

public partial class VRService : Service
{
    protected internal VRService(Handle handle) : base(handle) { }
    public bool VRAvailable
    {
        get => Get<bool>("VRAvailable")!;
        set => Set("VRAvailable", value);
    }
    public bool VREnabled
    {
        get => Get<bool>("VREnabled")!;
        set => Set("VREnabled", value);
    }
    public object? GetControllerState(Enum.UserCFrame item) => Call<object?>("GetControllerState", [item])!;
    public object? GetUserCFrame(Enum.UserCFrame item) => Call<object?>("GetUserCFrame", [item])!;
    public object? GetUserCFrameEnabled(Enum.UserCFrame item) => Call<object?>("GetUserCFrameEnabled", [item])!;
    public object? SetControllerHaptic(Enum.UserCFrame item, double amplitude, double seconds, double? frequency = null) => Call<object?>("SetControllerHaptic", [item, amplitude, seconds, frequency])!;
}

public partial class Vector2Value : ValueBase
{
    protected internal Vector2Value(Handle handle) : base(handle) { }
    public Vector2Value() : base(Create("Vector2Value")) { }
    public Vector2Value(Instance? parent) : base(Create("Vector2Value")) => Parent = parent!;
    public Vector2 Value
    {
        get => Get<Vector2>("Value")!;
        set => Set("Value", value);
    }
}

public partial class Vector3Value : ValueBase
{
    protected internal Vector3Value(Handle handle) : base(handle) { }
    public Vector3Value() : base(Create("Vector3Value")) { }
    public Vector3Value(Instance? parent) : base(Create("Vector3Value")) => Parent = parent!;
    public Vector3 Value
    {
        get => Get<Vector3>("Value")!;
        set => Set("Value", value);
    }
}

public partial class VectorForce : Constraint
{
    protected internal VectorForce(Handle handle) : base(handle) { }
    public VectorForce() : base(Create("VectorForce")) { }
    public VectorForce(Instance? parent) : base(Create("VectorForce")) => Parent = parent!;
    public bool ApplyAtCenterOfMass
    {
        get => Get<bool>("ApplyAtCenterOfMass")!;
        set => Set("ApplyAtCenterOfMass", value);
    }
    public Vector3 Force
    {
        get => Get<Vector3>("Force")!;
        set => Set("Force", value);
    }
    public object? RelativeTo
    {
        get => Get<object?>("RelativeTo")!;
        set => Set("RelativeTo", value);
    }
}

public partial class VectorForce2D : Constraint2D
{
    protected internal VectorForce2D(Handle handle) : base(handle) { }
    public VectorForce2D() : base(Create("VectorForce2D")) { }
    public VectorForce2D(Instance? parent) : base(Create("VectorForce2D")) => Parent = parent!;
}

public partial class VehicleSeat : Seat
{
    protected internal VehicleSeat(Handle handle) : base(handle) { }
    public VehicleSeat() : base(Create("VehicleSeat")) { }
    public VehicleSeat(Instance? parent) : base(Create("VehicleSeat")) => Parent = parent!;
    public bool AreHingesDetected
    {
        get => Get<bool>("AreHingesDetected")!;
        set => Set("AreHingesDetected", value);
    }
    public bool HeadsUpDisplay
    {
        get => Get<bool>("HeadsUpDisplay")!;
        set => Set("HeadsUpDisplay", value);
    }
    public double MaxSpeed
    {
        get => Get<double>("MaxSpeed")!;
        set => Set("MaxSpeed", value);
    }
    public double Steer
    {
        get => Get<double>("Steer")!;
        set => Set("Steer", value);
    }
    public double SteerFloat
    {
        get => Get<double>("SteerFloat")!;
        set => Set("SteerFloat", value);
    }
    public double Throttle
    {
        get => Get<double>("Throttle")!;
        set => Set("Throttle", value);
    }
    public double ThrottleFloat
    {
        get => Get<double>("ThrottleFloat")!;
        set => Set("ThrottleFloat", value);
    }
    public double Torque
    {
        get => Get<double>("Torque")!;
        set => Set("Torque", value);
    }
    public double TurnSpeed
    {
        get => Get<double>("TurnSpeed")!;
        set => Set("TurnSpeed", value);
    }
}

public partial class ViewportFrame : GuiObject
{
    protected internal ViewportFrame(Handle handle) : base(handle) { }
    public ViewportFrame() : base(Create("ViewportFrame")) { }
    public ViewportFrame(Instance? parent) : base(Create("ViewportFrame")) => Parent = parent!;
    public bool AdaptiveQuality
    {
        get => Get<bool>("AdaptiveQuality")!;
        set => Set("AdaptiveQuality", value);
    }
    public Color3 Ambient
    {
        get => Get<Color3>("Ambient")!;
        set => Set("Ambient", value);
    }
    public bool ContinuousUpdate
    {
        get => Get<bool>("ContinuousUpdate")!;
        set => Set("ContinuousUpdate", value);
    }
    public object? CurrentCamera
    {
        get => Get<object?>("CurrentCamera")!;
        set => Set("CurrentCamera", value);
    }
    public Color3 ImageColor3
    {
        get => Get<Color3>("ImageColor3")!;
        set => Set("ImageColor3", value);
    }
    public double ImageTransparency
    {
        get => Get<double>("ImageTransparency")!;
        set => Set("ImageTransparency", value);
    }
    public Color3 LightColor
    {
        get => Get<Color3>("LightColor")!;
        set => Set("LightColor", value);
    }
    public Vector3 LightDirection
    {
        get => Get<Vector3>("LightDirection")!;
        set => Set("LightDirection", value);
    }
    public bool PostProcessing
    {
        get => Get<bool>("PostProcessing")!;
        set => Set("PostProcessing", value);
    }
    public double ResolutionScale
    {
        get => Get<double>("ResolutionScale")!;
        set => Set("ResolutionScale", value);
    }
    public bool Shadows
    {
        get => Get<bool>("Shadows")!;
        set => Set("Shadows", value);
    }
    public double UpdateRate
    {
        get => Get<double>("UpdateRate")!;
        set => Set("UpdateRate", value);
    }
    public bool UseWorldSkybox
    {
        get => Get<bool>("UseWorldSkybox")!;
        set => Set("UseWorldSkybox", value);
    }
}

public partial class VignetteEffect : LightingEffect
{
    protected internal VignetteEffect(Handle handle) : base(handle) { }
    public VignetteEffect() : base(Create("VignetteEffect")) { }
    public VignetteEffect(Instance? parent) : base(Create("VignetteEffect")) => Parent = parent!;
}

public partial class VolumetricFogEffect : LightingEffect
{
    protected internal VolumetricFogEffect(Handle handle) : base(handle) { }
    public VolumetricFogEffect() : base(Create("VolumetricFogEffect")) { }
    public VolumetricFogEffect(Instance? parent) : base(Create("VolumetricFogEffect")) => Parent = parent!;
    public double Anisotropy
    {
        get => Get<double>("Anisotropy")!;
        set => Set("Anisotropy", value);
    }
    public double HeightFalloff
    {
        get => Get<double>("HeightFalloff")!;
        set => Set("HeightFalloff", value);
    }
    public double NoiseScale
    {
        get => Get<double>("NoiseScale")!;
        set => Set("NoiseScale", value);
    }
    public double NoiseStrength
    {
        get => Get<double>("NoiseStrength")!;
        set => Set("NoiseStrength", value);
    }
    public double Scattering
    {
        get => Get<double>("Scattering")!;
        set => Set("Scattering", value);
    }
    public double StepCount
    {
        get => Get<double>("StepCount")!;
        set => Set("StepCount", value);
    }
}

public partial class VolumetricLightEffect : LightingEffect
{
    protected internal VolumetricLightEffect(Handle handle) : base(handle) { }
    public VolumetricLightEffect() : base(Create("VolumetricLightEffect")) { }
    public VolumetricLightEffect(Instance? parent) : base(Create("VolumetricLightEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class Water : Instance
{
    protected internal Water(Handle handle) : base(handle) { }
    public Water() : base(Create("Water")) { }
    public Water(Instance? parent) : base(Create("Water")) => Parent = parent!;
    public Color3 Absorption
    {
        get => Get<Color3>("Absorption")!;
        set => Set("Absorption", value);
    }
    public object? Adornee
    {
        get => Get<object?>("Adornee")!;
        set => Set("Adornee", value);
    }
    public double Choppiness
    {
        get => Get<double>("Choppiness")!;
        set => Set("Choppiness", value);
    }
    public double ClearCoat
    {
        get => Get<double>("ClearCoat")!;
        set => Set("ClearCoat", value);
    }
    public double ClearCoatRoughness
    {
        get => Get<double>("ClearCoatRoughness")!;
        set => Set("ClearCoatRoughness", value);
    }
    public bool Enabled
    {
        get => Get<bool>("Enabled")!;
        set => Set("Enabled", value);
    }
    public double FoamAmount
    {
        get => Get<double>("FoamAmount")!;
        set => Set("FoamAmount", value);
    }
    public double Height
    {
        get => Get<double>("Height")!;
        set => Set("Height", value);
    }
    public double IOR
    {
        get => Get<double>("IOR")!;
        set => Set("IOR", value);
    }
    public bool Ocean
    {
        get => Get<bool>("Ocean")!;
        set => Set("Ocean", value);
    }
    public double Octaves
    {
        get => Get<double>("Octaves")!;
        set => Set("Octaves", value);
    }
    public bool PlanarReflections
    {
        get => Get<bool>("PlanarReflections")!;
        set => Set("PlanarReflections", value);
    }
    public double Roughness
    {
        get => Get<double>("Roughness")!;
        set => Set("Roughness", value);
    }
    public double Speed
    {
        get => Get<double>("Speed")!;
        set => Set("Speed", value);
    }
    public double Strength
    {
        get => Get<double>("Strength")!;
        set => Set("Strength", value);
    }
    public double Thickness
    {
        get => Get<double>("Thickness")!;
        set => Set("Thickness", value);
    }
    public double Transmission
    {
        get => Get<double>("Transmission")!;
        set => Set("Transmission", value);
    }
    public double WindDirection
    {
        get => Get<double>("WindDirection")!;
        set => Set("WindDirection", value);
    }
    public double WindSpeed
    {
        get => Get<double>("WindSpeed")!;
        set => Set("WindSpeed", value);
    }
}

public partial class WaterCompartment : Instance
{
    protected internal WaterCompartment(Handle handle) : base(handle) { }
    public WaterCompartment() : base(Create("WaterCompartment")) { }
    public WaterCompartment(Instance? parent) : base(Create("WaterCompartment")) => Parent = parent!;
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public string MeshId
    {
        get => Get<string>("MeshId")!;
        set => Set("MeshId", value);
    }
    public double MeshIndex
    {
        get => Get<double>("MeshIndex")!;
        set => Set("MeshIndex", value);
    }
    public bool Sealed
    {
        get => Get<bool>("Sealed")!;
        set => Set("Sealed", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
}

public partial class WeatherEffect : LightingEffect
{
    protected internal WeatherEffect(Handle handle) : base(handle) { }
    public WeatherEffect() : base(Create("WeatherEffect")) { }
    public WeatherEffect(Instance? parent) : base(Create("WeatherEffect")) => Parent = parent!;
    public object? Azimuth
    {
        get => Get<object?>("Azimuth")!;
        set => Set("Azimuth", value);
    }
    public object? Elevation
    {
        get => Get<object?>("Elevation")!;
        set => Set("Elevation", value);
    }
    public object? LineCount
    {
        get => Get<object?>("LineCount")!;
        set => Set("LineCount", value);
    }
    public object? MaxExposure
    {
        get => Get<object?>("MaxExposure")!;
        set => Set("MaxExposure", value);
    }
    public object? MinExposure
    {
        get => Get<object?>("MinExposure")!;
        set => Set("MinExposure", value);
    }
    public object? Scale
    {
        get => Get<object?>("Scale")!;
        set => Set("Scale", value);
    }
    public object? SnowDistance
    {
        get => Get<object?>("SnowDistance")!;
        set => Set("SnowDistance", value);
    }
    public object? StepCount
    {
        get => Get<object?>("StepCount")!;
        set => Set("StepCount", value);
    }
    public object? WaterLevel
    {
        get => Get<object?>("WaterLevel")!;
        set => Set("WaterLevel", value);
    }
}

public partial class WebStreamClient : Instance
{
    protected internal WebStreamClient(Handle handle) : base(handle) { }
    public object? ConnectionState
    {
        get => Get<object?>("ConnectionState")!;
        set => Set("ConnectionState", value);
    }
    public Signal Closed
    {
        get => Get<Signal>("Closed")!;
    }
    public Signal Error
    {
        get => Get<Signal>("Error")!;
    }
    public Signal MessageReceived
    {
        get => Get<Signal>("MessageReceived")!;
    }
    public Signal Opened
    {
        get => Get<Signal>("Opened")!;
    }
    public object? Close() => Call<object?>("Close", [])!;
    public object? Send(string message) => Call<object?>("Send", [message])!;
}

public partial class WebviewService : Service
{
    protected internal WebviewService(Handle handle) : base(handle) { }
    public double CallCount
    {
        get => Get<double>("CallCount")!;
        set => Set("CallCount", value);
    }
    public object? Add(double arg1, double arg2) => Call<object?>("Add", [arg1, arg2])!;
    public object? Close() => Call<object?>("Close", [])!;
    public new object? Destroy() => Call<object?>("Destroy", [])!;
    public object? Echo() => Call<object?>("Echo", [])!;
    public object? Eval() => Call<object?>("Eval", [])!;
    public object? GetService(string arg1) => Call<object?>("GetService", [arg1])!;
    public object? IsOAuthCallback(string detected) => Call<object?>("IsOAuthCallback", [detected])!;
    public object? MakeColor(double arg1, double arg2, double arg3) => Call<object?>("MakeColor", [arg1, arg2, arg3])!;
    public object? Navigate() => Call<object?>("Navigate", [])!;
    public object? Open(string url, string? title = null) => Call<object?>("Open", [url, title])!;
    public object? PollOAuthResult(double arg1) => Call<object?>("PollOAuthResult", [arg1])!;
    public object? SetHtml() => Call<object?>("SetHtml", [])!;
    public object? SetTitle() => Call<object?>("SetTitle", [])!;
}

public partial class Weld : JointInstance
{
    protected internal Weld(Handle handle) : base(handle) { }
    public Weld() : base(Create("Weld")) { }
    public Weld(Instance? parent) : base(Create("Weld")) => Parent = parent!;
}

public partial class WeldConstraint : Constraint
{
    protected internal WeldConstraint(Handle handle) : base(handle) { }
    public WeldConstraint() : base(Create("WeldConstraint")) { }
    public WeldConstraint(Instance? parent) : base(Create("WeldConstraint")) => Parent = parent!;
    public new object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
    public object? Part0
    {
        get => Get<object?>("Part0")!;
        set => Set("Part0", value);
    }
    public object? Part1
    {
        get => Get<object?>("Part1")!;
        set => Set("Part1", value);
    }
}

public partial class WeldConstraint2D : Constraint2D
{
    protected internal WeldConstraint2D(Handle handle) : base(handle) { }
    public WeldConstraint2D() : base(Create("WeldConstraint2D")) { }
    public WeldConstraint2D(Instance? parent) : base(Create("WeldConstraint2D")) => Parent = parent!;
}

public partial class Window : Service
{
    protected internal Window(Handle handle) : base(handle) { }
    public object? GetResolution() => Call<object?>("GetResolution", [])!;
    public object? SetResolution(double height, double arg2) => Call<object?>("SetResolution", [height, arg2])!;
    public object? SetUIScale(double scale) => Call<object?>("SetUIScale", [scale])!;
}

public partial class WindowService : Service
{
    protected internal WindowService(Handle handle) : base(handle) { }
    public Vector2 Size
    {
        get => Get<Vector2>("Size")!;
        set => Set("Size", value);
    }
    public string Title
    {
        get => Get<string>("Title")!;
        set => Set("Title", value);
    }
    public object? GetSize() => Call<object?>("GetSize", [])!;
    public object? SetSize(double height, double arg2) => Call<object?>("SetSize", [height, arg2])!;
    public object? SetTitle(string title) => Call<object?>("SetTitle", [title])!;
}

public partial class Wire : Instance
{
    protected internal Wire(Handle handle) : base(handle) { }
    public Wire() : base(Create("Wire")) { }
    public Wire(Instance? parent) : base(Create("Wire")) => Parent = parent!;
    public bool Connected
    {
        get => Get<bool>("Connected")!;
        set => Set("Connected", value);
    }
    public object? SourceInstance
    {
        get => Get<object?>("SourceInstance")!;
        set => Set("SourceInstance", value);
    }
    public string SourceName
    {
        get => Get<string>("SourceName")!;
        set => Set("SourceName", value);
    }
    public object? TargetInstance
    {
        get => Get<object?>("TargetInstance")!;
        set => Set("TargetInstance", value);
    }
    public string TargetName
    {
        get => Get<string>("TargetName")!;
        set => Set("TargetName", value);
    }
}

public partial class Workspace : Service
{
    protected internal Workspace(Handle handle) : base(handle) { }
    public double AirDensity
    {
        get => Get<double>("AirDensity")!;
        set => Set("AirDensity", value);
    }
    public double AirTurbulenceIntensity
    {
        get => Get<double>("AirTurbulenceIntensity")!;
        set => Set("AirTurbulenceIntensity", value);
    }
    public bool AllowThirdPartySales
    {
        get => Get<bool>("AllowThirdPartySales")!;
        set => Set("AllowThirdPartySales", value);
    }
    public Enum.AuthorityMode AuthorityMode
    {
        get => Get<Enum.AuthorityMode>("AuthorityMode")!;
        set => Set("AuthorityMode", value);
    }
    public bool AutoSimulate
    {
        get => Get<bool>("AutoSimulate")!;
        set => Set("AutoSimulate", value);
    }
    public Enum.AvatarUnificationMode AvatarUnificationMode
    {
        get => Get<Enum.AvatarUnificationMode>("AvatarUnificationMode")!;
        set => Set("AvatarUnificationMode", value);
    }
    public Enum.ClientAnimatorThrottlingMode ClientAnimatorThrottling
    {
        get => Get<Enum.ClientAnimatorThrottlingMode>("ClientAnimatorThrottling")!;
        set => Set("ClientAnimatorThrottling", value);
    }
    public string CollisionGroupData
    {
        get => Get<string>("CollisionGroupData")!;
        set => Set("CollisionGroupData", value);
    }
    public Camera? CurrentCamera
    {
        get => Get<Camera?>("CurrentCamera")!;
        set => Set("CurrentCamera", value);
    }
    public double DistributedGameTime
    {
        get => Get<double>("DistributedGameTime")!;
        set => Set("DistributedGameTime", value);
    }
    public bool Enable3dRendering
    {
        get => Get<bool>("Enable3dRendering")!;
        set => Set("Enable3dRendering", value);
    }
    public Enum.RolloutState EnableSLIMAvatars
    {
        get => Get<Enum.RolloutState>("EnableSLIMAvatars")!;
        set => Set("EnableSLIMAvatars", value);
    }
    public Enum.RolloutState ExpandedTerrain
    {
        get => Get<Enum.RolloutState>("ExpandedTerrain")!;
        set => Set("ExpandedTerrain", value);
    }
    public bool ExplicitAutoJoints
    {
        get => Get<bool>("ExplicitAutoJoints")!;
        set => Set("ExplicitAutoJoints", value);
    }
    public bool FallHeightEnabled
    {
        get => Get<bool>("FallHeightEnabled")!;
        set => Set("FallHeightEnabled", value);
    }
    public double FallenPartsDestroyHeight
    {
        get => Get<double>("FallenPartsDestroyHeight")!;
        set => Set("FallenPartsDestroyHeight", value);
    }
    public bool FluidForces
    {
        get => Get<bool>("FluidForces")!;
        set => Set("FluidForces", value);
    }
    public Vector3 GlobalWind
    {
        get => Get<Vector3>("GlobalWind")!;
        set => Set("GlobalWind", value);
    }
    public double Gravity
    {
        get => Get<double>("Gravity")!;
        set => Set("Gravity", value);
    }
    public Vector3 GravityDirection
    {
        get => Get<Vector3>("GravityDirection")!;
        set => Set("GravityDirection", value);
    }
    public Enum.IKControlConstraintSupport IKControlConstraintSupport
    {
        get => Get<Enum.IKControlConstraintSupport>("IKControlConstraintSupport")!;
        set => Set("IKControlConstraintSupport", value);
    }
    public Enum.RolloutState ImprovedPhysicsReplication
    {
        get => Get<Enum.RolloutState>("ImprovedPhysicsReplication")!;
        set => Set("ImprovedPhysicsReplication", value);
    }
    public Enum.RolloutState InputSinkEnabled
    {
        get => Get<Enum.RolloutState>("InputSinkEnabled")!;
        set => Set("InputSinkEnabled", value);
    }
    public bool IsSimulating
    {
        get => Get<bool>("IsSimulating")!;
        set => Set("IsSimulating", value);
    }
    public double LODDistance
    {
        get => Get<double>("LODDistance")!;
        set => Set("LODDistance", value);
    }
    public Enum.RolloutState LayeredClothingCacheOptimizations
    {
        get => Get<Enum.RolloutState>("LayeredClothingCacheOptimizations")!;
        set => Set("LayeredClothingCacheOptimizations", value);
    }
    public Enum.ModelLevelOfDetail LevelOfDetail
    {
        get => Get<Enum.ModelLevelOfDetail>("LevelOfDetail")!;
        set => Set("LevelOfDetail", value);
    }
    public Enum.LuauTypeCheckMode LuauTypeCheckMode
    {
        get => Get<Enum.LuauTypeCheckMode>("LuauTypeCheckMode")!;
        set => Set("LuauTypeCheckMode", value);
    }
    public Enum.RolloutState MapTVRemoteToGamepadKeycodes
    {
        get => Get<Enum.RolloutState>("MapTVRemoteToGamepadKeycodes")!;
        set => Set("MapTVRemoteToGamepadKeycodes", value);
    }
    public double MaxDrawDistance
    {
        get => Get<double>("MaxDrawDistance")!;
        set => Set("MaxDrawDistance", value);
    }
    public Enum.MeshPartHeadsAndAccessories MeshPartHeadsAndAccessories
    {
        get => Get<Enum.MeshPartHeadsAndAccessories>("MeshPartHeadsAndAccessories")!;
        set => Set("MeshPartHeadsAndAccessories", value);
    }
    public Enum.RolloutState MeshStreamingAndImprovedLods
    {
        get => Get<Enum.RolloutState>("MeshStreamingAndImprovedLods")!;
        set => Set("MeshStreamingAndImprovedLods", value);
    }
    public CFrame ModelMeshCFrame
    {
        get => Get<CFrame>("ModelMeshCFrame")!;
        set => Set("ModelMeshCFrame", value);
    }
    public Vector3 ModelMeshSize
    {
        get => Get<Vector3>("ModelMeshSize")!;
        set => Set("ModelMeshSize", value);
    }
    public Enum.ModelStreamingBehavior ModelStreamingBehavior
    {
        get => Get<Enum.ModelStreamingBehavior>("ModelStreamingBehavior")!;
        set => Set("ModelStreamingBehavior", value);
    }
    public Enum.ModelStreamingMode ModelStreamingMode
    {
        get => Get<Enum.ModelStreamingMode>("ModelStreamingMode")!;
        set => Set("ModelStreamingMode", value);
    }
    public bool NeedsPivotMigration
    {
        get => Get<bool>("NeedsPivotMigration")!;
        set => Set("NeedsPivotMigration", value);
    }
    public Enum.RolloutState NextGenerationPhysicsSolver
    {
        get => Get<Enum.RolloutState>("NextGenerationPhysicsSolver")!;
        set => Set("NextGenerationPhysicsSolver", value);
    }
    public Enum.RolloutState NextGenerationReplication
    {
        get => Get<Enum.RolloutState>("NextGenerationReplication")!;
        set => Set("NextGenerationReplication", value);
    }
    public Enum.RolloutState ParticlesUseDynamicWind
    {
        get => Get<Enum.RolloutState>("ParticlesUseDynamicWind")!;
        set => Set("ParticlesUseDynamicWind", value);
    }
    public Enum.PathfindingUseImprovedSearch PathfindingUseImprovedSearch
    {
        get => Get<Enum.PathfindingUseImprovedSearch>("PathfindingUseImprovedSearch")!;
        set => Set("PathfindingUseImprovedSearch", value);
    }
    public Enum.PhysicsSteppingMethod PhysicsSteppingMethod
    {
        get => Get<Enum.PhysicsSteppingMethod>("PhysicsSteppingMethod")!;
        set => Set("PhysicsSteppingMethod", value);
    }
    public Enum.PlayerCharacterDestroyBehavior PlayerCharacterDestroyBehavior
    {
        get => Get<Enum.PlayerCharacterDestroyBehavior>("PlayerCharacterDestroyBehavior")!;
        set => Set("PlayerCharacterDestroyBehavior", value);
    }
    public Enum.RolloutState PlayerScriptsUseInputActionSystem
    {
        get => Get<Enum.RolloutState>("PlayerScriptsUseInputActionSystem")!;
        set => Set("PlayerScriptsUseInputActionSystem", value);
    }
    public Enum.PredictiveStreamingMode PredictiveStreamingMode
    {
        get => Get<Enum.PredictiveStreamingMode>("PredictiveStreamingMode")!;
        set => Set("PredictiveStreamingMode", value);
    }
    public Enum.RejectCharacterDeletions RejectCharacterDeletions
    {
        get => Get<Enum.RejectCharacterDeletions>("RejectCharacterDeletions")!;
        set => Set("RejectCharacterDeletions", value);
    }
    public bool RenderCulling
    {
        get => Get<bool>("RenderCulling")!;
        set => Set("RenderCulling", value);
    }
    public Enum.RenderingCacheOptimizationMode RenderingCacheOptimizations
    {
        get => Get<Enum.RenderingCacheOptimizationMode>("RenderingCacheOptimizations")!;
        set => Set("RenderingCacheOptimizations", value);
    }
    public double ReplicateInstanceDestroySetting
    {
        get => Get<double>("ReplicateInstanceDestroySetting")!;
        set => Set("ReplicateInstanceDestroySetting", value);
    }
    public Enum.ReplicationMode ReplicationFrequency
    {
        get => Get<Enum.ReplicationMode>("ReplicationFrequency")!;
        set => Set("ReplicationFrequency", value);
    }
    public Enum.ReplicationMode ReplicationThroughput
    {
        get => Get<Enum.ReplicationMode>("ReplicationThroughput")!;
        set => Set("ReplicationThroughput", value);
    }
    public Enum.AnimatorRetargetingMode Retargeting
    {
        get => Get<Enum.AnimatorRetargetingMode>("Retargeting")!;
        set => Set("Retargeting", value);
    }
    public Enum.SandboxedInstanceMode SandboxedInstanceMode
    {
        get => Get<Enum.SandboxedInstanceMode>("SandboxedInstanceMode")!;
        set => Set("SandboxedInstanceMode", value);
    }
    public double ScaleFactor
    {
        get => Get<double>("ScaleFactor")!;
        set => Set("ScaleFactor", value);
    }
    public Enum.SignalBehavior SignalBehavior2
    {
        get => Get<Enum.SignalBehavior>("SignalBehavior2")!;
        set => Set("SignalBehavior2", value);
    }
    public bool SimulatePhysics
    {
        get => Get<bool>("SimulatePhysics")!;
        set => Set("SimulatePhysics", value);
    }
    public double SimulationRate
    {
        get => Get<double>("SimulationRate")!;
        set => Set("SimulationRate", value);
    }
    public Enum.StreamOutBehavior StreamOutBehavior
    {
        get => Get<Enum.StreamOutBehavior>("StreamOutBehavior")!;
        set => Set("StreamOutBehavior", value);
    }
    public bool StreamingAdaptiveRadius
    {
        get => Get<bool>("StreamingAdaptiveRadius")!;
        set => Set("StreamingAdaptiveRadius", value);
    }
    public bool StreamingEnabled
    {
        get => Get<bool>("StreamingEnabled")!;
        set => Set("StreamingEnabled", value);
    }
    public Enum.StreamingIntegrityMode StreamingIntegrityMode
    {
        get => Get<Enum.StreamingIntegrityMode>("StreamingIntegrityMode")!;
        set => Set("StreamingIntegrityMode", value);
    }
    public object? StreamingMinRadius
    {
        get => Get<object?>("StreamingMinRadius")!;
        set => Set("StreamingMinRadius", value);
    }
    public double StreamingTargetRadius
    {
        get => Get<double>("StreamingTargetRadius")!;
        set => Set("StreamingTargetRadius", value);
    }
    public Terrain? Terrain
    {
        get => Get<Terrain?>("Terrain")!;
        set => Set("Terrain", value);
    }
    public bool TerrainWeldsFixed
    {
        get => Get<bool>("TerrainWeldsFixed")!;
        set => Set("TerrainWeldsFixed", value);
    }
    public Enum.RolloutState TouchEventsUseCollisionGroups
    {
        get => Get<Enum.RolloutState>("TouchEventsUseCollisionGroups")!;
        set => Set("TouchEventsUseCollisionGroups", value);
    }
    public bool TouchesUseCollisionGroups
    {
        get => Get<bool>("TouchesUseCollisionGroups")!;
        set => Set("TouchesUseCollisionGroups", value);
    }
    public Enum.RolloutState UseFixedSimulation
    {
        get => Get<Enum.RolloutState>("UseFixedSimulation")!;
        set => Set("UseFixedSimulation", value);
    }
    public Enum.RolloutState UseNewLuauTypeSolver
    {
        get => Get<Enum.RolloutState>("UseNewLuauTypeSolver")!;
        set => Set("UseNewLuauTypeSolver", value);
    }
    public Enum.RolloutState ValidateEnabledProximityPrompt
    {
        get => Get<Enum.RolloutState>("ValidateEnabledProximityPrompt")!;
        set => Set("ValidateEnabledProximityPrompt", value);
    }
    public double Wind
    {
        get => Get<double>("Wind")!;
        set => Set("Wind", value);
    }
    public Vector3 WindDirection
    {
        get => Get<Vector3>("WindDirection")!;
        set => Set("WindDirection", value);
    }
    public Signal FinishedReplicating
    {
        get => Get<Signal>("FinishedReplicating")!;
    }
    public Enum.Dimension Dimension
    {
        get => Get<Enum.Dimension>("Dimension")!;
        set => Set("Dimension", value);
    }
    public object? ConfigureCellStreaming(params object?[] arguments) => Call<object?>("ConfigureCellStreaming", arguments)!;
    public object? ConfigureRewind() => Call<object?>("ConfigureRewind", [])!;
    public object? CreateInputReplay(params object?[] arguments) => Call<object?>("CreateInputReplay", arguments)!;
    public object? DestroyInputReplay(params object?[] arguments) => Call<object?>("DestroyInputReplay", arguments)!;
    public bool Disable3D() => Call<bool>("Disable3D", [])!;
    public bool Enable3D() => Call<bool>("Enable3D", [])!;
    public object? FindPartOnRay(Ray ray, object? arg2 = null, object? arg3 = null, bool? IgnoreWater = null) => Call<object?>("FindPartOnRay", [ray, arg2, arg3, IgnoreWater])!;
    public object? FindPartOnRayWithIgnoreList(Ray ray, object? arg2 = null, object? arg3 = null, bool? IgnoreWater = null) => Call<object?>("FindPartOnRayWithIgnoreList", [ray, arg2, arg3, IgnoreWater])!;
    public object? GetCellStreamingStats(params object?[] arguments) => Call<object?>("GetCellStreamingStats", arguments)!;
    public object? GetHistoricalTransform() => Call<object?>("GetHistoricalTransform", [])!;
    public object? GetInputReplayState(params object?[] arguments) => Call<object?>("GetInputReplayState", arguments)!;
    public double GetNumAwakeParts() => Call<double>("GetNumAwakeParts", [])!;
    public BasePart[] GetPartBoundsInBox(CFrame cframe, Vector3 size, OverlapParams? @params = null) => Call<BasePart[]>("GetPartBoundsInBox", [cframe, size, @params])!;
    public BasePart[] GetPartBoundsInRadius(Vector3 center, double radius, OverlapParams? @params = null) => Call<BasePart[]>("GetPartBoundsInRadius", [center, radius, @params])!;
    public BasePart[] GetPartsInPart(BasePart part, OverlapParams? @params = null) => Call<BasePart[]>("GetPartsInPart", [part, @params])!;
    public object? GetPhysicsThrottling() => Call<object?>("GetPhysicsThrottling", [])!;
    public double GetRealPhysicsFPS() => Call<double>("GetRealPhysicsFPS", [])!;
    public object? GetRewindStats() => Call<object?>("GetRewindStats", [])!;
    public object? GetRewindTime() => Call<object?>("GetRewindTime", [])!;
    public object? GetUnloadedRegions() => Call<object?>("GetUnloadedRegions", [])!;
    public object? GetWindowDimensions() => Call<object?>("GetWindowDimensions", [])!;
    public object? GetWorldCells(params object?[] arguments) => Call<object?>("GetWorldCells", arguments)!;
    public object? JoinToOutsiders() => Call<object?>("JoinToOutsiders", [])!;
    public object? LoadRegion() => Call<object?>("LoadRegion", [])!;
    public object? PGSIsEnabled() => Call<object?>("PGSIsEnabled", [])!;
    public object? PushReplayInput(params object?[] arguments) => Call<object?>("PushReplayInput", arguments)!;
    public RaycastResult? Raycast(Vector3 origin, Vector3 direction, RaycastParams? @params = null) => Call<RaycastResult?>("Raycast", [origin, direction, @params])!;
    public object? RaycastRewind() => Call<object?>("RaycastRewind", [])!;
    public object? ReconcileInputReplay(params object?[] arguments) => Call<object?>("ReconcileInputReplay", arguments)!;
    public object? RegisterWorldCell(params object?[] arguments) => Call<object?>("RegisterWorldCell", arguments)!;
    public object? RetryWorldCell(params object?[] arguments) => Call<object?>("RetryWorldCell", arguments)!;
    public object? SetCellStreamingFocus(params object?[] arguments) => Call<object?>("SetCellStreamingFocus", arguments)!;
    public object? UnjoinFromOutsiders() => Call<object?>("UnjoinFromOutsiders", [])!;
    public object? UnloadRegion() => Call<object?>("UnloadRegion", [])!;
    public object? UnregisterWorldCell(params object?[] arguments) => Call<object?>("UnregisterWorldCell", arguments)!;
}

public partial class Workspace2D : Service
{
    protected internal Workspace2D(Handle handle) : base(handle) { }
    public double BodyCount
    {
        get => Get<double>("BodyCount")!;
        set => Set("BodyCount", value);
    }
    public object? CurrentCamera
    {
        get => Get<object?>("CurrentCamera")!;
        set => Set("CurrentCamera", value);
    }
    public Vector2 Gravity
    {
        get => Get<Vector2>("Gravity")!;
        set => Set("Gravity", value);
    }
    public bool ViewportBounds
    {
        get => Get<bool>("ViewportBounds")!;
        set => Set("ViewportBounds", value);
    }
    public Vector2 ViewportSize
    {
        get => Get<Vector2>("ViewportSize")!;
        set => Set("ViewportSize", value);
    }
    public object? GetPartBoundsInBox() => Call<object?>("GetPartBoundsInBox", [])!;
    public object? GetPartBoundsInRadius() => Call<object?>("GetPartBoundsInRadius", [])!;
    public object? GetPartsInPart() => Call<object?>("GetPartsInPart", [])!;
    public object? Raycast(Vector2 origin, Vector2 direction) => Call<object?>("Raycast", [origin, direction])!;
    public object? Spherecast() => Call<object?>("Spherecast", [])!;
}

public partial class World2D : Instance
{
    protected internal World2D(Handle handle) : base(handle) { }
    public World2D() : base(Create("World2D")) { }
    public World2D(Instance? parent) : base(Create("World2D")) => Parent = parent!;
    public object? Ambient
    {
        get => Get<object?>("Ambient")!;
        set => Set("Ambient", value);
    }
    public object? Enabled
    {
        get => Get<object?>("Enabled")!;
        set => Set("Enabled", value);
    }
}

public partial class ZipService : Service
{
    protected internal ZipService(Handle handle) : base(handle) { }
    public object? ExtractZip(string zip_path, string extract_to) => Call<object?>("ExtractZip", [zip_path, extract_to])!;
    public object? GetZipContents(string zip_path) => Call<object?>("GetZipContents", [zip_path])!;
}

public partial class Animated : LuaObject
{
    internal Animated(LuaReference reference) : base(reference) { }
    public bool IsUri
    {
        get => Get<bool>("IsUri")!;
        set => Set("IsUri", value);
    }
    public string Uri
    {
        get => Get<string>("Uri")!;
        set => Set("Uri", value);
    }
    public static Animated FromBuffer(object? arg1 = null) => CallStatic<Animated>("Animated", "fromBuffer", [arg1])!;
    public static Animated FromBytes(object? arg1 = null) => CallStatic<Animated>("Animated", "fromBytes", [arg1])!;
    public static Animated FromUri(string arg1) => CallStatic<Animated>("Animated", "fromUri", [arg1])!;
}

public partial class Axes : LuaObject
{
    internal Axes(LuaReference reference) : base(reference) { }
    public bool X
    {
        get => Get<bool>("X")!;
        set => Set("X", value);
    }
    public bool Y
    {
        get => Get<bool>("Y")!;
        set => Set("Y", value);
    }
    public bool Z
    {
        get => Get<bool>("Z")!;
        set => Set("Z", value);
    }
    public Axes(params object?[] arguments) : base(Construct("Axes", "new", arguments)) { }
    public static Axes All => GetStatic<Axes>("Axes", "all")!;
    public static Axes None => GetStatic<Axes>("Axes", "none")!;
}

public partial class BrickColor : LuaObject
{
    internal BrickColor(LuaReference reference) : base(reference) { }
    public double B
    {
        get => Get<double>("B")!;
        set => Set("B", value);
    }
    public Color3 Color
    {
        get => Get<Color3>("Color")!;
        set => Set("Color", value);
    }
    public double G
    {
        get => Get<double>("G")!;
        set => Set("G", value);
    }
    public string Name
    {
        get => Get<string>("Name")!;
        set => Set("Name", value);
    }
    public double Number
    {
        get => Get<double>("Number")!;
        set => Set("Number", value);
    }
    public double R
    {
        get => Get<double>("R")!;
        set => Set("R", value);
    }
    public static BrickColor Blue() => CallStatic<BrickColor>("BrickColor", "Blue", [])!;
    public static BrickColor DarkGray() => CallStatic<BrickColor>("BrickColor", "DarkGray", [])!;
    public static BrickColor Gray() => CallStatic<BrickColor>("BrickColor", "Gray", [])!;
    public static BrickColor Green() => CallStatic<BrickColor>("BrickColor", "Green", [])!;
    public static BrickColor Red() => CallStatic<BrickColor>("BrickColor", "Red", [])!;
    public static BrickColor Yellow() => CallStatic<BrickColor>("BrickColor", "Yellow", [])!;
    public BrickColor(object? value = null) : base(Construct("BrickColor", "new", [value])) { }
    public BrickColor(double r, double g, double b) : base(Construct("BrickColor", "new", [r, g, b])) { }
    public static BrickColor Palette(double index) => CallStatic<BrickColor>("BrickColor", "palette", [index])!;
    public static BrickColor Random() => CallStatic<BrickColor>("BrickColor", "random", [])!;
    public static BrickColor Black => GetStatic<BrickColor>("BrickColor", "Black")!;
    public static BrickColor White => GetStatic<BrickColor>("BrickColor", "White")!;
}

public partial class ColorSequence : LuaObject
{
    internal ColorSequence(LuaReference reference) : base(reference) { }
    public object? Keypoints
    {
        get => Get<object?>("Keypoints")!;
        set => Set("Keypoints", value);
    }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public object? Value
    {
        get => Get<object?>("Value")!;
        set => Set("Value", value);
    }
    public ColorSequence(Color3 color) : base(Construct("ColorSequence", "new", [color])) { }
    public ColorSequence(Color3 start, Color3 finish) : base(Construct("ColorSequence", "new", [start, finish])) { }
    public ColorSequence(ColorSequenceKeypoint[] keypoints) : base(Construct("ColorSequence", "new", [keypoints])) { }
}

public partial class ColorSequenceKeypoint : LuaObject
{
    internal ColorSequenceKeypoint(LuaReference reference) : base(reference) { }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public object? Value
    {
        get => Get<object?>("Value")!;
        set => Set("Value", value);
    }
    public ColorSequenceKeypoint(double time, Color3 color) : base(Construct("ColorSequenceKeypoint", "new", [time, color])) { }
}

public partial class Content : LuaObject
{
    internal Content(LuaReference reference) : base(reference) { }
    public object? GetObject
    {
        get => Get<object?>("GetObject")!;
        set => Set("GetObject", value);
    }
    public bool IsObject
    {
        get => Get<bool>("IsObject")!;
        set => Set("IsObject", value);
    }
    public bool IsUri
    {
        get => Get<bool>("IsUri")!;
        set => Set("IsUri", value);
    }
    public double ObjectId
    {
        get => Get<double>("ObjectId")!;
        set => Set("ObjectId", value);
    }
    public string Uri
    {
        get => Get<string>("Uri")!;
        set => Set("Uri", value);
    }
    public static Content FromAssetId(double id) => CallStatic<Content>("Content", "fromAssetId", [id])!;
    public static Content FromObject() => CallStatic<Content>("Content", "fromObject", [])!;
    public static Content FromUri(string arg1) => CallStatic<Content>("Content", "fromUri", [arg1])!;
}

public partial class DataStore : LuaObject
{
    internal DataStore(LuaReference reference) : base(reference) { }
    public string Name
    {
        get => Get<string>("Name")!;
        set => Set("Name", value);
    }
    public string Scope
    {
        get => Get<string>("Scope")!;
        set => Set("Scope", value);
    }
    public Task<object?> GetAsync(string key) => CallAsync<object?>("GetAsync", [key]);
    public Task SetAsync(string key, object? value = null) => CallAsync("SetAsync", [key, value]);
    public Task<object?> UpdateAsync(string key, Delegate transform) => CallAsync<object?>("UpdateAsync", [key, transform]);
    public Task<object?> RemoveAsync(string key) => CallAsync<object?>("RemoveAsync", [key]);
    public Task<double> IncrementAsync(string key, double? delta = null) => CallAsync<double>("IncrementAsync", [key, delta]);
    public Task<object?> GetVersionAsync(string key, string version) => CallAsync<object?>("GetVersionAsync", [key, version]);
    public Task<DataStorePages> ListVersionsAsync(string key, object? sortDirection = null, double? minDate = null, double? maxDate = null, double? pageSize = null) => CallAsync<DataStorePages>("ListVersionsAsync", [key, sortDirection, minDate, maxDate, pageSize]);
    public Task RemoveVersionAsync(string key, string version) => CallAsync("RemoveVersionAsync", [key, version]);
    public Task<DataStorePages> GetSortedAsync(bool? ascending = null, double? pageSize = null, double? minValue = null, double? maxValue = null) => CallAsync<DataStorePages>("GetSortedAsync", [ascending, pageSize, minValue, maxValue]);
}

public partial class DataStoreKeyInfo : LuaObject
{
    internal DataStoreKeyInfo(LuaReference reference) : base(reference) { }
    public object? GetMetadata() => Call<object?>("GetMetadata", [])!;
    public object? GetUserIds() => Call<object?>("GetUserIds", [])!;
}

public partial class DataStorePages : LuaObject
{
    internal DataStorePages(LuaReference reference) : base(reference) { }
    public object?[] GetCurrentPage() => Call<object?[]>("GetCurrentPage", [])!;
    public Task AdvanceToNextPageAsync() => CallAsync("AdvanceToNextPageAsync", []);
}

public partial class DateTime : LuaObject
{
    internal DateTime(LuaReference reference) : base(reference) { }
    public double UnixTimestamp
    {
        get => Get<double>("UnixTimestamp")!;
        set => Set("UnixTimestamp", value);
    }
    public double UnixTimestampMillis
    {
        get => Get<double>("UnixTimestampMillis")!;
        set => Set("UnixTimestampMillis", value);
    }
    public object? FormatLocalTime(params object?[] arguments) => Call<object?>("FormatLocalTime", arguments)!;
    public object? FormatUniversalTime(params object?[] arguments) => Call<object?>("FormatUniversalTime", arguments)!;
    public object? ToIsoDate(params object?[] arguments) => Call<object?>("ToIsoDate", arguments)!;
    public object? ToLocalTime(params object?[] arguments) => Call<object?>("ToLocalTime", arguments)!;
    public object? ToUniversalTime(params object?[] arguments) => Call<object?>("ToUniversalTime", arguments)!;
    public static DateTime? FromIsoDate(string iso) => CallStatic<DateTime?>("DateTime", "fromIsoDate", [iso])!;
    public static DateTime FromLocalTime(double? year = null, double? month = null, double? day = null, double? hour = null, double? minute = null, double? second = null, double? millisecond = null) => CallStatic<DateTime>("DateTime", "fromLocalTime", [year, month, day, hour, minute, second, millisecond])!;
    public static DateTime FromUniversalTime(double? year = null, double? month = null, double? day = null, double? hour = null, double? minute = null, double? second = null, double? millisecond = null) => CallStatic<DateTime>("DateTime", "fromUniversalTime", [year, month, day, hour, minute, second, millisecond])!;
    public static DateTime FromUnixTimestamp(double seconds) => CallStatic<DateTime>("DateTime", "fromUnixTimestamp", [seconds])!;
    public static DateTime Now() => CallStatic<DateTime>("DateTime", "now", [])!;
}

public partial class DockWidgetPluginGuiInfo : LuaObject
{
    internal DockWidgetPluginGuiInfo(LuaReference reference) : base(reference) { }
    public double FloatingXSize
    {
        get => Get<double>("FloatingXSize")!;
        set => Set("FloatingXSize", value);
    }
    public double FloatingYSize
    {
        get => Get<double>("FloatingYSize")!;
        set => Set("FloatingYSize", value);
    }
    public object? InitialDockState
    {
        get => Get<object?>("InitialDockState")!;
        set => Set("InitialDockState", value);
    }
    public bool InitialEnabled
    {
        get => Get<bool>("InitialEnabled")!;
        set => Set("InitialEnabled", value);
    }
    public bool InitialEnabledShouldOverrideRestore
    {
        get => Get<bool>("InitialEnabledShouldOverrideRestore")!;
        set => Set("InitialEnabledShouldOverrideRestore", value);
    }
    public double MinHeight
    {
        get => Get<double>("MinHeight")!;
        set => Set("MinHeight", value);
    }
    public double MinWidth
    {
        get => Get<double>("MinWidth")!;
        set => Set("MinWidth", value);
    }
    public DockWidgetPluginGuiInfo(object? arg1, bool initial_enabled, bool override_enabled_restore, double floating_x_size, double floating_y_size, double min_width, double min_height) : base(Construct("DockWidgetPluginGuiInfo", "new", [arg1, initial_enabled, override_enabled_restore, floating_x_size, floating_y_size, min_width, min_height])) { }
}

public partial class Faces : LuaObject
{
    internal Faces(LuaReference reference) : base(reference) { }
    public bool Back
    {
        get => Get<bool>("Back")!;
        set => Set("Back", value);
    }
    public bool Bottom
    {
        get => Get<bool>("Bottom")!;
        set => Set("Bottom", value);
    }
    public bool Front
    {
        get => Get<bool>("Front")!;
        set => Set("Front", value);
    }
    public bool Left
    {
        get => Get<bool>("Left")!;
        set => Set("Left", value);
    }
    public bool Right
    {
        get => Get<bool>("Right")!;
        set => Set("Right", value);
    }
    public bool Top
    {
        get => Get<bool>("Top")!;
        set => Set("Top", value);
    }
    public Faces(params Enum.NormalId[] arguments) : base(Construct("Faces", "new", arguments.Cast<object?>().ToArray())) { }
    public static Faces All => GetStatic<Faces>("Faces", "all")!;
    public static Faces None => GetStatic<Faces>("Faces", "none")!;
}

public partial class Font : LuaObject
{
    internal Font(LuaReference reference) : base(reference) { }
    public bool Bold
    {
        get => Get<bool>("Bold")!;
        set => Set("Bold", value);
    }
    public string Family
    {
        get => Get<string>("Family")!;
        set => Set("Family", value);
    }
    public bool FromMemory
    {
        get => Get<bool>("FromMemory")!;
        set => Set("FromMemory", value);
    }
    public object? Style
    {
        get => Get<object?>("Style")!;
        set => Set("Style", value);
    }
    public object? Weight
    {
        get => Get<object?>("Weight")!;
        set => Set("Weight", value);
    }
    public static Font FromEnum(Enum.Font font) => CallStatic<Font>("Font", "fromEnum", [font])!;
    public static Font FromId(double id) => CallStatic<Font>("Font", "fromId", [id])!;
    public static Font FromName(string family) => CallStatic<Font>("Font", "fromName", [family])!;
    public Font(string family) : base(Construct("Font", "new", [family])) { }
}

public partial class InstanceHandle : LuaObject
{
    internal InstanceHandle(LuaReference reference) : base(reference) { }
    public object? Get_(params object?[] arguments) => Call<object?>("Get", arguments)!;
    public Task<object?> WaitAsync(params object?[] arguments) => CallAsync<object?>("Wait", arguments);
    public InstanceHandle() : base(Construct("InstanceHandle", "new", [])) { }
}

public partial class NumberSequence : LuaObject
{
    internal NumberSequence(LuaReference reference) : base(reference) { }
    public double Envelope
    {
        get => Get<double>("Envelope")!;
        set => Set("Envelope", value);
    }
    public object? Keypoints
    {
        get => Get<object?>("Keypoints")!;
        set => Set("Keypoints", value);
    }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
    public NumberSequence(double value) : base(Construct("NumberSequence", "new", [value])) { }
    public NumberSequence(double start, double finish) : base(Construct("NumberSequence", "new", [start, finish])) { }
    public NumberSequence(NumberSequenceKeypoint[] keypoints) : base(Construct("NumberSequence", "new", [keypoints])) { }
}

public partial class NumberSequenceKeypoint : LuaObject
{
    internal NumberSequenceKeypoint(LuaReference reference) : base(reference) { }
    public double Envelope
    {
        get => Get<double>("Envelope")!;
        set => Set("Envelope", value);
    }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public double Value
    {
        get => Get<double>("Value")!;
        set => Set("Value", value);
    }
    public NumberSequenceKeypoint(double time, double value, double? envelope = null) : base(Construct("NumberSequenceKeypoint", "new", [time, value, envelope])) { }
}

public partial class OverlapParams : LuaObject
{
    internal OverlapParams(LuaReference reference) : base(reference) { }
    public bool BruteForceAllSlow
    {
        get => Get<bool>("BruteForceAllSlow")!;
        set => Set("BruteForceAllSlow", value);
    }
    public string CollisionGroup
    {
        get => Get<string>("CollisionGroup")!;
        set => Set("CollisionGroup", value);
    }
    public object? ExcludeInstances
    {
        get => Get<object?>("ExcludeInstances")!;
        set => Set("ExcludeInstances", value);
    }
    public object? FilterDescendantsInstances
    {
        get => Get<object?>("FilterDescendantsInstances")!;
        set => Set("FilterDescendantsInstances", value);
    }
    public object? FilterType
    {
        get => Get<object?>("FilterType")!;
        set => Set("FilterType", value);
    }
    public object? IncludeInstances
    {
        get => Get<object?>("IncludeInstances")!;
        set => Set("IncludeInstances", value);
    }
    public double MaxParts
    {
        get => Get<double>("MaxParts")!;
        set => Set("MaxParts", value);
    }
    public bool RespectCanCollide
    {
        get => Get<bool>("RespectCanCollide")!;
        set => Set("RespectCanCollide", value);
    }
    public double Tolerance
    {
        get => Get<double>("Tolerance")!;
        set => Set("Tolerance", value);
    }
    public object? AddToFilter(params object?[] arguments) => Call<object?>("AddToFilter", arguments)!;
    public OverlapParams() : base(Construct("OverlapParams", "new", [])) { }
}

public partial class Path2DControlPoint : LuaObject
{
    internal Path2DControlPoint(LuaReference reference) : base(reference) { }
    public UDim2 LeftTangent
    {
        get => Get<UDim2>("LeftTangent")!;
        set => Set("LeftTangent", value);
    }
    public UDim2 Position
    {
        get => Get<UDim2>("Position")!;
        set => Set("Position", value);
    }
    public UDim2 RightTangent
    {
        get => Get<UDim2>("RightTangent")!;
        set => Set("RightTangent", value);
    }
    public Path2DControlPoint() : base(Construct("Path2DControlPoint", "new", [])) { }
}

public partial class PathWaypoint : LuaObject
{
    internal PathWaypoint(LuaReference reference) : base(reference) { }
    public object? Action
    {
        get => Get<object?>("Action")!;
        set => Set("Action", value);
    }
    public string Label
    {
        get => Get<string>("Label")!;
        set => Set("Label", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public PathWaypoint(Vector3 z, object? arg2 = null, string? label = null) : base(Construct("PathWaypoint", "new", [z, arg2, label])) { }
}

public partial class PhysicalProperties : LuaObject
{
    internal PhysicalProperties(LuaReference reference) : base(reference) { }
    public double Density
    {
        get => Get<double>("Density")!;
        set => Set("Density", value);
    }
    public double Elasticity
    {
        get => Get<double>("Elasticity")!;
        set => Set("Elasticity", value);
    }
    public double ElasticityWeight
    {
        get => Get<double>("ElasticityWeight")!;
        set => Set("ElasticityWeight", value);
    }
    public double Friction
    {
        get => Get<double>("Friction")!;
        set => Set("Friction", value);
    }
    public double FrictionWeight
    {
        get => Get<double>("FrictionWeight")!;
        set => Set("FrictionWeight", value);
    }
    public PhysicalProperties(double density, double friction, double elasticity, double? frictionWeight = null, double? elasticityWeight = null) : base(Construct("PhysicalProperties", "new", [density, friction, elasticity, frictionWeight, elasticityWeight])) { }
    public static PhysicalProperties Default => GetStatic<PhysicalProperties>("PhysicalProperties", "default")!;
}

public partial class Quaternion : LuaObject
{
    internal Quaternion(LuaReference reference) : base(reference) { }
    public double Magnitude
    {
        get => Get<double>("Magnitude")!;
        set => Set("Magnitude", value);
    }
    public object? Unit
    {
        get => Get<object?>("Unit")!;
        set => Set("Unit", value);
    }
    public double W
    {
        get => Get<double>("W")!;
        set => Set("W", value);
    }
    public double X
    {
        get => Get<double>("X")!;
        set => Set("X", value);
    }
    public double Y
    {
        get => Get<double>("Y")!;
        set => Set("Y", value);
    }
    public double Z
    {
        get => Get<double>("Z")!;
        set => Set("Z", value);
    }
    public Quaternion Conjugate() => Call<Quaternion>("Conjugate", [])!;
    public double Dot(Quaternion other) => Call<double>("Dot", [other])!;
    public Quaternion Inverse() => Call<Quaternion>("Inverse", [])!;
    public Quaternion Lerp(Quaternion other, double alpha) => Call<Quaternion>("Lerp", [other, alpha])!;
    public Quaternion Slerp(Quaternion other, double alpha) => Call<Quaternion>("Slerp", [other, alpha])!;
    public (Vector3, double) ToAxisAngle() => Call<(Vector3, double)>("ToAxisAngle", [])!;
    public static Quaternion FromAxisAngle(Vector3 z, double angle) => CallStatic<Quaternion>("Quaternion", "fromAxisAngle", [z, angle])!;
    public Quaternion(double? x = null, double? y = null, double? z = null, double? w = null) : base(Construct("Quaternion", "new", [x, y, z, w])) { }
    public static Quaternion Identity => GetStatic<Quaternion>("Quaternion", "identity")!;
}

public partial class Random : LuaObject
{
    internal Random(LuaReference reference) : base(reference) { }
    public Random Clone() => Call<Random>("Clone", [])!;
    public double NextInteger(double minimum, double maximum) => Call<double>("NextInteger", [minimum, maximum])!;
    /// <summary>Accepts either zero arguments or both minimum and maximum.</summary>
    public double NextNumber(double? minimum = null, double? maximum = null) => Call<double>("NextNumber", [minimum, maximum])!;
    public Vector3 NextUnitVector() => Call<Vector3>("NextUnitVector", [])!;
    /// <summary>Shuffles a table in place.</summary>
    public void Shuffle(object?[] items) => Call("Shuffle", [items]);
    public Random(double? seed = null) : base(Construct("Random", "new", [seed])) { }
}

public partial class Ray : LuaObject
{
    internal Ray(LuaReference reference) : base(reference) { }
    public object? Direction
    {
        get => Get<object?>("Direction")!;
        set => Set("Direction", value);
    }
    public object? Origin
    {
        get => Get<object?>("Origin")!;
        set => Set("Origin", value);
    }
    public object? Unit
    {
        get => Get<object?>("Unit")!;
        set => Set("Unit", value);
    }
    public object? ClosestPoint(params object?[] arguments) => Call<object?>("ClosestPoint", arguments)!;
    public object? Distance(params object?[] arguments) => Call<object?>("Distance", arguments)!;
    public Ray(Vector3 origin, Vector3 direction) : base(Construct("Ray", "new", [origin, direction])) { }
}

public partial class RaycastParams : LuaObject
{
    internal RaycastParams(LuaReference reference) : base(reference) { }
    public bool BruteForceAllSlow
    {
        get => Get<bool>("BruteForceAllSlow")!;
        set => Set("BruteForceAllSlow", value);
    }
    public string CollisionGroup
    {
        get => Get<string>("CollisionGroup")!;
        set => Set("CollisionGroup", value);
    }
    public object? ExcludeInstances
    {
        get => Get<object?>("ExcludeInstances")!;
        set => Set("ExcludeInstances", value);
    }
    public object? FilterDescendantsInstances
    {
        get => Get<object?>("FilterDescendantsInstances")!;
        set => Set("FilterDescendantsInstances", value);
    }
    public object? FilterType
    {
        get => Get<object?>("FilterType")!;
        set => Set("FilterType", value);
    }
    public bool IgnoreWater
    {
        get => Get<bool>("IgnoreWater")!;
        set => Set("IgnoreWater", value);
    }
    public object? IncludeInstances
    {
        get => Get<object?>("IncludeInstances")!;
        set => Set("IncludeInstances", value);
    }
    public bool RespectCanCollide
    {
        get => Get<bool>("RespectCanCollide")!;
        set => Set("RespectCanCollide", value);
    }
    public object? AddToFilter(params object?[] arguments) => Call<object?>("AddToFilter", arguments)!;
    public RaycastParams() : base(Construct("RaycastParams", "new", [])) { }
}

public partial class RaycastResult : LuaObject
{
    internal RaycastResult(LuaReference reference) : base(reference) { }
    public double Distance
    {
        get => Get<double>("Distance")!;
        set => Set("Distance", value);
    }
    public object? Instance
    {
        get => Get<object?>("Instance")!;
        set => Set("Instance", value);
    }
    public object? Material
    {
        get => Get<object?>("Material")!;
        set => Set("Material", value);
    }
    public object? Normal
    {
        get => Get<object?>("Normal")!;
        set => Set("Normal", value);
    }
    public Vector3 Position
    {
        get => Get<Vector3>("Position")!;
        set => Set("Position", value);
    }
    public RaycastResult() : base(Construct("RaycastResult", "new", [])) { }
}

public partial class Region3 : LuaObject
{
    internal Region3(LuaReference reference) : base(reference) { }
    public CFrame CFrame
    {
        get => Get<CFrame>("CFrame")!;
        set => Set("CFrame", value);
    }
    public object? Max
    {
        get => Get<object?>("Max")!;
        set => Set("Max", value);
    }
    public object? Min
    {
        get => Get<object?>("Min")!;
        set => Set("Min", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
    public object? ExpandToGrid(params object?[] arguments) => Call<object?>("ExpandToGrid", arguments)!;
    public Region3(Vector3 min, Vector3 max) : base(Construct("Region3", "new", [min, max])) { }
}

public partial class Region3int16 : LuaObject
{
    internal Region3int16(LuaReference reference) : base(reference) { }
    public object? Max
    {
        get => Get<object?>("Max")!;
        set => Set("Max", value);
    }
    public object? Min
    {
        get => Get<object?>("Min")!;
        set => Set("Min", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
    public Region3int16() : base(Construct("Region3int16", "new", [])) { }
}

public partial class SecurityCapabilities : LuaObject
{
    internal SecurityCapabilities(LuaReference reference) : base(reference) { }
    public object? Add(params object?[] arguments) => Call<object?>("Add", arguments)!;
    public object? Contains(params object?[] arguments) => Call<object?>("Contains", arguments)!;
    public object? Remove(params object?[] arguments) => Call<object?>("Remove", arguments)!;
    public static SecurityCapabilities FromCurrent() => CallStatic<SecurityCapabilities>("SecurityCapabilities", "fromCurrent", [])!;
    public SecurityCapabilities() : base(Construct("SecurityCapabilities", "new", [])) { }
}

public partial class Spline : LuaObject
{
    internal Spline(LuaReference reference) : base(reference) { }
    public bool Closed
    {
        get => Get<bool>("Closed")!;
        set => Set("Closed", value);
    }
    public double Length
    {
        get => Get<double>("Length")!;
        set => Set("Length", value);
    }
    public bool Linear
    {
        get => Get<bool>("Linear")!;
        set => Set("Linear", value);
    }
    public object? Points
    {
        get => Get<object?>("Points")!;
        set => Set("Points", value);
    }
    public double SegmentCount
    {
        get => Get<double>("SegmentCount")!;
        set => Set("SegmentCount", value);
    }
    public object? GetCFrame(params object?[] arguments) => Call<object?>("GetCFrame", arguments)!;
    public object? GetCFrameAtDistance(params object?[] arguments) => Call<object?>("GetCFrameAtDistance", arguments)!;
    public object? GetClosestPoint(params object?[] arguments) => Call<object?>("GetClosestPoint", arguments)!;
    public object? GetDistanceAtT(params object?[] arguments) => Call<object?>("GetDistanceAtT", arguments)!;
    public object? GetPosition(params object?[] arguments) => Call<object?>("GetPosition", arguments)!;
    public object? GetPositionAtDistance(params object?[] arguments) => Call<object?>("GetPositionAtDistance", arguments)!;
    public object? GetTAtDistance(params object?[] arguments) => Call<object?>("GetTAtDistance", arguments)!;
    public object? GetTangent(params object?[] arguments) => Call<object?>("GetTangent", arguments)!;
    public object? GetTangentAtDistance(params object?[] arguments) => Call<object?>("GetTangentAtDistance", arguments)!;
    public object? Sample(params object?[] arguments) => Call<object?>("Sample", arguments)!;
    public Spline() : base(Construct("Spline", "new", [])) { }
}

public partial class TerrainRegion : LuaObject
{
    internal TerrainRegion(LuaReference reference) : base(reference) { }
    public string ClassName
    {
        get => Get<string>("ClassName")!;
        set => Set("ClassName", value);
    }
    public Vector3 Size
    {
        get => Get<Vector3>("Size")!;
        set => Set("Size", value);
    }
    public object? Destroy(params object?[] arguments) => Call<object?>("Destroy", arguments)!;
}

public partial class TweenInfo : LuaObject
{
    internal TweenInfo(LuaReference reference) : base(reference) { }
    public double DelayTime
    {
        get => Get<double>("DelayTime")!;
        set => Set("DelayTime", value);
    }
    public object? EasingDirection
    {
        get => Get<object?>("EasingDirection")!;
        set => Set("EasingDirection", value);
    }
    public object? EasingStyle
    {
        get => Get<object?>("EasingStyle")!;
        set => Set("EasingStyle", value);
    }
    public double RepeatCount
    {
        get => Get<double>("RepeatCount")!;
        set => Set("RepeatCount", value);
    }
    public bool Reverses
    {
        get => Get<bool>("Reverses")!;
        set => Set("Reverses", value);
    }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public TweenInfo(double? time = null, Enum.EasingStyle? easingStyle = null, Enum.EasingDirection? easingDirection = null, double? repeatCount = null, bool? reverses = null, double? delayTime = null) : base(Construct("TweenInfo", "new", [time, easingStyle, easingDirection, repeatCount, reverses, delayTime])) { }
    public static TweenInfo Default => GetStatic<TweenInfo>("TweenInfo", "default")!;
}

public partial class UniqueId : LuaObject
{
    internal UniqueId(LuaReference reference) : base(reference) { }
    public double Index
    {
        get => Get<double>("Index")!;
        set => Set("Index", value);
    }
    public double Random
    {
        get => Get<double>("Random")!;
        set => Set("Random", value);
    }
    public double Time
    {
        get => Get<double>("Time")!;
        set => Set("Time", value);
    }
    public UniqueId() : base(Construct("UniqueId", "new", [])) { }
}

public partial class Vector2int16 : LuaObject
{
    internal Vector2int16(LuaReference reference) : base(reference) { }
    public double X
    {
        get => Get<double>("X")!;
        set => Set("X", value);
    }
    public double Y
    {
        get => Get<double>("Y")!;
        set => Set("Y", value);
    }
    public Vector2int16(double? x = null, double? y = null) : base(Construct("Vector2int16", "new", [x, y])) { }
    public static Vector2int16 Zero => GetStatic<Vector2int16>("Vector2int16", "zero")!;
}

public partial class Vector3int16 : LuaObject
{
    internal Vector3int16(LuaReference reference) : base(reference) { }
    public double X
    {
        get => Get<double>("X")!;
        set => Set("X", value);
    }
    public double Y
    {
        get => Get<double>("Y")!;
        set => Set("Y", value);
    }
    public double Z
    {
        get => Get<double>("Z")!;
        set => Set("Z", value);
    }
    public Vector3int16(double? x = null, double? y = null, double? z = null) : base(Construct("Vector3int16", "new", [x, y, z])) { }
    public static Vector3int16 Zero => GetStatic<Vector3int16>("Vector3int16", "zero")!;
}

internal static class GeneratedTypes
{
    internal static readonly Dictionary<string, Func<Handle, Instance>> Instances = new()
    {
        ["Instance"] = static handle => new Instance(handle),
        ["Service"] = static handle => new Service(handle),
        ["AccountService"] = static handle => new AccountService(handle),
        ["Model"] = static handle => new Model(handle),
        ["Actor"] = static handle => new Actor(handle),
        ["Adorn"] = static handle => new Adorn(handle),
        ["Aerodynamics"] = static handle => new Aerodynamics(handle),
        ["Constraint"] = static handle => new Constraint(handle),
        ["AlignOrientation"] = static handle => new AlignOrientation(handle),
        ["Constraint2D"] = static handle => new Constraint2D(handle),
        ["AlignOrientation2D"] = static handle => new AlignOrientation2D(handle),
        ["AlignPosition2D"] = static handle => new AlignPosition2D(handle),
        ["LightingEffect"] = static handle => new LightingEffect(handle),
        ["AmbientOcclusionDetailEffect"] = static handle => new AmbientOcclusionDetailEffect(handle),
        ["AngularVelocity2D"] = static handle => new AngularVelocity2D(handle),
        ["Image"] = static handle => new Image(handle),
        ["AnimatedImageInstance"] = static handle => new AnimatedImageInstance(handle),
        ["Animation"] = static handle => new Animation(handle),
        ["AnimationClip"] = static handle => new AnimationClip(handle),
        ["AnimationController"] = static handle => new AnimationController(handle),
        ["AnimationTrack"] = static handle => new AnimationTrack(handle),
        ["Animator"] = static handle => new Animator(handle),
        ["AntiAliasingEffect"] = static handle => new AntiAliasingEffect(handle),
        ["PartAdornment"] = static handle => new PartAdornment(handle),
        ["ArcHandles"] = static handle => new ArcHandles(handle),
        ["AsepriteService"] = static handle => new AsepriteService(handle),
        ["AssetService"] = static handle => new AssetService(handle),
        ["Atmosphere"] = static handle => new Atmosphere(handle),
        ["Attachment"] = static handle => new Attachment(handle),
        ["GuiBase"] = static handle => new GuiBase(handle),
        ["GuiBase2d"] = static handle => new GuiBase2d(handle),
        ["GuiObject"] = static handle => new GuiObject(handle),
        ["WorldObject2D"] = static handle => new WorldObject2D(handle),
        ["Attachment2D"] = static handle => new Attachment2D(handle),
        ["AudioAnalyzer"] = static handle => new AudioAnalyzer(handle),
        ["AudioChorus"] = static handle => new AudioChorus(handle),
        ["AudioCompressor"] = static handle => new AudioCompressor(handle),
        ["AudioDeviceInput"] = static handle => new AudioDeviceInput(handle),
        ["AudioDeviceOutput"] = static handle => new AudioDeviceOutput(handle),
        ["AudioDistortion"] = static handle => new AudioDistortion(handle),
        ["AudioEcho"] = static handle => new AudioEcho(handle),
        ["AudioEmitter"] = static handle => new AudioEmitter(handle),
        ["AudioEqualizer"] = static handle => new AudioEqualizer(handle),
        ["AudioFader"] = static handle => new AudioFader(handle),
        ["AudioFilter"] = static handle => new AudioFilter(handle),
        ["AudioFlanger"] = static handle => new AudioFlanger(handle),
        ["AudioGate"] = static handle => new AudioGate(handle),
        ["AudioLimiter"] = static handle => new AudioLimiter(handle),
        ["AudioListener"] = static handle => new AudioListener(handle),
        ["AudioPitchShifter"] = static handle => new AudioPitchShifter(handle),
        ["AudioPlayer"] = static handle => new AudioPlayer(handle),
        ["AudioReverb"] = static handle => new AudioReverb(handle),
        ["AudioTremolo"] = static handle => new AudioTremolo(handle),
        ["AutoExposureEffect"] = static handle => new AutoExposureEffect(handle),
        ["Backpack"] = static handle => new Backpack(handle),
        ["BallSocketConstraint"] = static handle => new BallSocketConstraint(handle),
        ["BasePart"] = static handle => new BasePart(handle),
        ["BasePlayerGui"] = static handle => new BasePlayerGui(handle),
        ["BaseScript"] = static handle => new BaseScript(handle),
        ["Beam"] = static handle => new Beam(handle),
        ["LayerCollector"] = static handle => new LayerCollector(handle),
        ["BillboardGui"] = static handle => new BillboardGui(handle),
        ["BindableEvent"] = static handle => new BindableEvent(handle),
        ["BindableFunction"] = static handle => new BindableFunction(handle),
        ["BloomEffect"] = static handle => new BloomEffect(handle),
        ["BlurEffect"] = static handle => new BlurEffect(handle),
        ["BlurImageFilter"] = static handle => new BlurImageFilter(handle),
        ["BodyMover"] = static handle => new BodyMover(handle),
        ["BodyGyro"] = static handle => new BodyGyro(handle),
        ["BodyPosition"] = static handle => new BodyPosition(handle),
        ["BoneAttachment"] = static handle => new BoneAttachment(handle),
        ["ValueBase"] = static handle => new ValueBase(handle),
        ["BoolValue"] = static handle => new BoolValue(handle),
        ["BoxHandleAdornment"] = static handle => new BoxHandleAdornment(handle),
        ["BrickColorValue"] = static handle => new BrickColorValue(handle),
        ["CFrameValue"] = static handle => new CFrameValue(handle),
        ["Camera"] = static handle => new Camera(handle),
        ["Camera2D"] = static handle => new Camera2D(handle),
        ["CanvasGroup"] = static handle => new CanvasGroup(handle),
        ["CausticsEffect"] = static handle => new CausticsEffect(handle),
        ["ChangeHistoryService"] = static handle => new ChangeHistoryService(handle),
        ["ChannelTabsConfiguration"] = static handle => new ChannelTabsConfiguration(handle),
        ["CharacterAnimator"] = static handle => new CharacterAnimator(handle),
        ["CharacterController"] = static handle => new CharacterController(handle),
        ["Part2D"] = static handle => new Part2D(handle),
        ["CharacterController2D"] = static handle => new CharacterController2D(handle),
        ["CharacterInput"] = static handle => new CharacterInput(handle),
        ["CharacterModel"] = static handle => new CharacterModel(handle),
        ["CharacterMotor"] = static handle => new CharacterMotor(handle),
        ["CharacterPhysicsSolver"] = static handle => new CharacterPhysicsSolver(handle),
        ["CharacterService"] = static handle => new CharacterService(handle),
        ["ChatInputBarConfiguration"] = static handle => new ChatInputBarConfiguration(handle),
        ["ChatWindowConfiguration"] = static handle => new ChatWindowConfiguration(handle),
        ["SoundEffect"] = static handle => new SoundEffect(handle),
        ["ChorusSoundEffect"] = static handle => new ChorusSoundEffect(handle),
        ["ChromaticAberrationEffect"] = static handle => new ChromaticAberrationEffect(handle),
        ["ClickDetector"] = static handle => new ClickDetector(handle),
        ["Cloth"] = static handle => new Cloth(handle),
        ["Clouds"] = static handle => new Clouds(handle),
        ["CollaborationService"] = static handle => new CollaborationService(handle),
        ["CollectionService"] = static handle => new CollectionService(handle),
        ["CollisionController"] = static handle => new CollisionController(handle),
        ["Color3Value"] = static handle => new Color3Value(handle),
        ["ColorCorrectionEffect"] = static handle => new ColorCorrectionEffect(handle),
        ["ColorGradingEffect"] = static handle => new ColorGradingEffect(handle),
        ["ColorLUTEffect"] = static handle => new ColorLUTEffect(handle),
        ["ColorSequenceValue"] = static handle => new ColorSequenceValue(handle),
        ["CompressorSoundEffect"] = static handle => new CompressorSoundEffect(handle),
        ["ConeHandleAdornment"] = static handle => new ConeHandleAdornment(handle),
        ["Configuration"] = static handle => new Configuration(handle),
        ["ConsoleService"] = static handle => new ConsoleService(handle),
        ["ContentProvider"] = static handle => new ContentProvider(handle),
        ["ContextActionService"] = static handle => new ContextActionService(handle),
        ["CylinderHandleAdornment"] = static handle => new CylinderHandleAdornment(handle),
        ["CylindricalConstraint"] = static handle => new CylindricalConstraint(handle),
        ["DDGIEffect"] = static handle => new DDGIEffect(handle),
        ["DataModel"] = static handle => new DataModel(handle),
        ["DataStoreService"] = static handle => new DataStoreService(handle),
        ["Debris"] = static handle => new Debris(handle),
        ["Decal"] = static handle => new Decal(handle),
        ["DepthOfFieldEffect"] = static handle => new DepthOfFieldEffect(handle),
        ["DialogService"] = static handle => new DialogService(handle),
        ["DiscordRPC"] = static handle => new DiscordRPC(handle),
        ["Distortion"] = static handle => new Distortion(handle),
        ["DistortionSoundEffect"] = static handle => new DistortionSoundEffect(handle),
        ["DitheringEffect"] = static handle => new DitheringEffect(handle),
        ["Frame"] = static handle => new Frame(handle),
        ["DockWidgetPluginGui"] = static handle => new DockWidgetPluginGui(handle),
        ["DoubleConstrainedValue"] = static handle => new DoubleConstrainedValue(handle),
        ["DynamicResolutionEffect"] = static handle => new DynamicResolutionEffect(handle),
        ["EchoSoundEffect"] = static handle => new EchoSoundEffect(handle),
        ["EditableImage"] = static handle => new EditableImage(handle),
        ["EditableMesh"] = static handle => new EditableMesh(handle),
        ["EditableSound"] = static handle => new EditableSound(handle),
        ["EditorService"] = static handle => new EditorService(handle),
        ["EmissiveGIEffect"] = static handle => new EmissiveGIEffect(handle),
        ["EncodingService"] = static handle => new EncodingService(handle),
        ["EpipolarScatteringEffect"] = static handle => new EpipolarScatteringEffect(handle),
        ["EqualizerSoundEffect"] = static handle => new EqualizerSoundEffect(handle),
        ["ExampleService"] = static handle => new ExampleService(handle),
        ["ExportService"] = static handle => new ExportService(handle),
        ["ExporterService"] = static handle => new ExporterService(handle),
        ["Filesystem"] = static handle => new Filesystem(handle),
        ["FilmGrainEffect"] = static handle => new FilmGrainEffect(handle),
        ["FlangeSoundEffect"] = static handle => new FlangeSoundEffect(handle),
        ["FogEffect"] = static handle => new FogEffect(handle),
        ["Folder"] = static handle => new Folder(handle),
        ["GPUCompute"] = static handle => new GPUCompute(handle),
        ["GetTextBoundsParams"] = static handle => new GetTextBoundsParams(handle),
        ["GitService"] = static handle => new GitService(handle),
        ["GroundDetector"] = static handle => new GroundDetector(handle),
        ["GuiButton"] = static handle => new GuiButton(handle),
        ["GuiService"] = static handle => new GuiService(handle),
        ["Handles"] = static handle => new Handles(handle),
        ["Highlight"] = static handle => new Highlight(handle),
        ["HingeConstraint"] = static handle => new HingeConstraint(handle),
        ["HingeConstraint2D"] = static handle => new HingeConstraint2D(handle),
        ["HttpService"] = static handle => new HttpService(handle),
        ["Humanoid"] = static handle => new Humanoid(handle),
        ["IconService"] = static handle => new IconService(handle),
        ["ImageButton"] = static handle => new ImageButton(handle),
        ["ImageLabel"] = static handle => new ImageLabel(handle),
        ["InputObject"] = static handle => new InputObject(handle),
        ["InsertService"] = static handle => new InsertService(handle),
        ["InstancedModel"] = static handle => new InstancedModel(handle),
        ["IntConstrainedValue"] = static handle => new IntConstrainedValue(handle),
        ["IntValue"] = static handle => new IntValue(handle),
        ["Part"] = static handle => new Part(handle),
        ["MeshPart"] = static handle => new MeshPart(handle),
        ["PartOperation"] = static handle => new PartOperation(handle),
        ["IntersectOperation"] = static handle => new IntersectOperation(handle),
        ["JointInstance"] = static handle => new JointInstance(handle),
        ["Keyframe"] = static handle => new Keyframe(handle),
        ["KeyframeMarker"] = static handle => new KeyframeMarker(handle),
        ["KeyframeSequence"] = static handle => new KeyframeSequence(handle),
        ["KinemiumService"] = static handle => new KinemiumService(handle),
        ["LensFlareEffect"] = static handle => new LensFlareEffect(handle),
        ["Light"] = static handle => new Light(handle),
        ["Lighting"] = static handle => new Lighting(handle),
        ["LineForce2D"] = static handle => new LineForce2D(handle),
        ["LineHandleAdornment"] = static handle => new LineHandleAdornment(handle),
        ["LinearVelocity"] = static handle => new LinearVelocity(handle),
        ["LinearVelocity2D"] = static handle => new LinearVelocity2D(handle),
        ["LocalScript"] = static handle => new LocalScript(handle),
        ["LocalizationService"] = static handle => new LocalizationService(handle),
        ["LocalizationTable"] = static handle => new LocalizationTable(handle),
        ["LogService"] = static handle => new LogService(handle),
        ["LuauService"] = static handle => new LuauService(handle),
        ["MarketplaceService"] = static handle => new MarketplaceService(handle),
        ["MaterialService"] = static handle => new MaterialService(handle),
        ["MaterialVariant"] = static handle => new MaterialVariant(handle),
        ["MatrixService"] = static handle => new MatrixService(handle),
        ["MemoryStoreService"] = static handle => new MemoryStoreService(handle),
        ["MessagingService"] = static handle => new MessagingService(handle),
        ["Mirror"] = static handle => new Mirror(handle),
        ["ModService"] = static handle => new ModService(handle),
        ["Model2D"] = static handle => new Model2D(handle),
        ["ModuleScript"] = static handle => new ModuleScript(handle),
        ["MotionBlurEffect"] = static handle => new MotionBlurEffect(handle),
        ["Motor6D"] = static handle => new Motor6D(handle),
        ["Mouse"] = static handle => new Mouse(handle),
        ["MovementController"] = static handle => new MovementController(handle),
        ["NativePluginLoader"] = static handle => new NativePluginLoader(handle),
        ["NavigationPath2D"] = static handle => new NavigationPath2D(handle),
        ["NegateOperation"] = static handle => new NegateOperation(handle),
        ["NetworkEmulator"] = static handle => new NetworkEmulator(handle),
        ["NightSkyEffect"] = static handle => new NightSkyEffect(handle),
        ["NoCollisionConstraint"] = static handle => new NoCollisionConstraint(handle),
        ["NumberRangeValue"] = static handle => new NumberRangeValue(handle),
        ["NumberSequenceValue"] = static handle => new NumberSequenceValue(handle),
        ["NumberValue"] = static handle => new NumberValue(handle),
        ["ObjectValue"] = static handle => new ObjectValue(handle),
        ["Packages"] = static handle => new Packages(handle),
        ["ParticleEmitter"] = static handle => new ParticleEmitter(handle),
        ["ParticleEmitter2D"] = static handle => new ParticleEmitter2D(handle),
        ["Path"] = static handle => new Path(handle),
        ["Path2D"] = static handle => new Path2D(handle),
        ["PathfindingService"] = static handle => new PathfindingService(handle),
        ["PathfindingService2D"] = static handle => new PathfindingService2D(handle),
        ["Physics"] = static handle => new Physics(handle),
        ["PhysicsModel"] = static handle => new PhysicsModel(handle),
        ["PhysicsService"] = static handle => new PhysicsService(handle),
        ["PitchShiftSoundEffect"] = static handle => new PitchShiftSoundEffect(handle),
        ["PlaneConstraint"] = static handle => new PlaneConstraint(handle),
        ["Player"] = static handle => new Player(handle),
        ["PlayerGui"] = static handle => new PlayerGui(handle),
        ["PlayerScripts"] = static handle => new PlayerScripts(handle),
        ["Players"] = static handle => new Players(handle),
        ["PlaytestService"] = static handle => new PlaytestService(handle),
        ["Plugin"] = static handle => new Plugin(handle),
        ["PluginAction"] = static handle => new PluginAction(handle),
        ["PluginMarketplace"] = static handle => new PluginMarketplace(handle),
        ["PluginMenu"] = static handle => new PluginMenu(handle),
        ["PluginToolbar"] = static handle => new PluginToolbar(handle),
        ["PluginToolbarButton"] = static handle => new PluginToolbarButton(handle),
        ["PointLight"] = static handle => new PointLight(handle),
        ["PointLight2D"] = static handle => new PointLight2D(handle),
        ["Pose"] = static handle => new Pose(handle),
        ["PostProcess"] = static handle => new PostProcess(handle),
        ["PostProcess2D"] = static handle => new PostProcess2D(handle),
        ["PrismaticConstraint"] = static handle => new PrismaticConstraint(handle),
        ["PrismaticConstraint2D"] = static handle => new PrismaticConstraint2D(handle),
        ["ProfilerService"] = static handle => new ProfilerService(handle),
        ["Project"] = static handle => new Project(handle),
        ["ProjectedDecal"] = static handle => new ProjectedDecal(handle),
        ["ProximityPrompt"] = static handle => new ProximityPrompt(handle),
        ["RayValue"] = static handle => new RayValue(handle),
        ["ReflectionProbe"] = static handle => new ReflectionProbe(handle),
        ["ReflectionProbeEffect"] = static handle => new ReflectionProbeEffect(handle),
        ["ReflectionService"] = static handle => new ReflectionService(handle),
        ["RemoteEvent"] = static handle => new RemoteEvent(handle),
        ["RemoteFunction"] = static handle => new RemoteFunction(handle),
        ["RenderQualityEffect"] = static handle => new RenderQualityEffect(handle),
        ["RenderSettings"] = static handle => new RenderSettings(handle),
        ["ReplicatedFirst"] = static handle => new ReplicatedFirst(handle),
        ["ReplicatedStorage"] = static handle => new ReplicatedStorage(handle),
        ["ReplicatorService"] = static handle => new ReplicatorService(handle),
        ["ReverbSoundEffect"] = static handle => new ReverbSoundEffect(handle),
        ["RigidBody2D"] = static handle => new RigidBody2D(handle),
        ["RigidConstraint"] = static handle => new RigidConstraint(handle),
        ["RodConstraint"] = static handle => new RodConstraint(handle),
        ["RopeConstraint"] = static handle => new RopeConstraint(handle),
        ["RopeConstraint2D"] = static handle => new RopeConstraint2D(handle),
        ["RotationController"] = static handle => new RotationController(handle),
        ["RunService"] = static handle => new RunService(handle),
        ["SSAOEffect"] = static handle => new SSAOEffect(handle),
        ["SSGIEffect"] = static handle => new SSGIEffect(handle),
        ["ScatterModel"] = static handle => new ScatterModel(handle),
        ["SceneService"] = static handle => new SceneService(handle),
        ["ScreenGui"] = static handle => new ScreenGui(handle),
        ["ScreenSpaceCavityEffect"] = static handle => new ScreenSpaceCavityEffect(handle),
        ["ScreenSpaceConeTracingEffect"] = static handle => new ScreenSpaceConeTracingEffect(handle),
        ["ScreenSpaceOutlineEffect"] = static handle => new ScreenSpaceOutlineEffect(handle),
        ["ScreenSpaceReflectionsEffect"] = static handle => new ScreenSpaceReflectionsEffect(handle),
        ["Script"] = static handle => new Script(handle),
        ["ScriptContext"] = static handle => new ScriptContext(handle),
        ["ScriptEditorService"] = static handle => new ScriptEditorService(handle),
        ["ScrollingFrame"] = static handle => new ScrollingFrame(handle),
        ["Seat"] = static handle => new Seat(handle),
        ["Selection"] = static handle => new Selection(handle),
        ["SelectionBox"] = static handle => new SelectionBox(handle),
        ["SerializationService"] = static handle => new SerializationService(handle),
        ["ServerScriptService"] = static handle => new ServerScriptService(handle),
        ["ServerStorage"] = static handle => new ServerStorage(handle),
        ["Shape2D"] = static handle => new Shape2D(handle),
        ["SharedStorage"] = static handle => new SharedStorage(handle),
        ["SharedTableRegistry"] = static handle => new SharedTableRegistry(handle),
        ["Sky"] = static handle => new Sky(handle),
        ["SkyLightEffect"] = static handle => new SkyLightEffect(handle),
        ["SoftBody"] = static handle => new SoftBody(handle),
        ["Sound"] = static handle => new Sound(handle),
        ["SoundGroup"] = static handle => new SoundGroup(handle),
        ["SoundService"] = static handle => new SoundService(handle),
        ["SpaceService"] = static handle => new SpaceService(handle),
        ["SpawnLocation"] = static handle => new SpawnLocation(handle),
        ["SpecialMesh"] = static handle => new SpecialMesh(handle),
        ["SphereHandleAdornment"] = static handle => new SphereHandleAdornment(handle),
        ["SplineValue"] = static handle => new SplineValue(handle),
        ["SpotLight"] = static handle => new SpotLight(handle),
        ["SpringConstraint"] = static handle => new SpringConstraint(handle),
        ["SpringConstraint2D"] = static handle => new SpringConstraint2D(handle),
        ["Sprite2D"] = static handle => new Sprite2D(handle),
        ["StarterCharacterScripts"] = static handle => new StarterCharacterScripts(handle),
        ["StarterGear"] = static handle => new StarterGear(handle),
        ["StarterGui"] = static handle => new StarterGui(handle),
        ["StarterPack"] = static handle => new StarterPack(handle),
        ["StarterPlayer"] = static handle => new StarterPlayer(handle),
        ["StateMachine"] = static handle => new StateMachine(handle),
        ["Stats"] = static handle => new Stats(handle),
        ["StringValue"] = static handle => new StringValue(handle),
        ["Studio"] = static handle => new Studio(handle),
        ["StudioService"] = static handle => new StudioService(handle),
        ["StudioTheme"] = static handle => new StudioTheme(handle),
        ["StudioThemeService"] = static handle => new StudioThemeService(handle),
        ["SunLightEffect"] = static handle => new SunLightEffect(handle),
        ["SunRaysEffect"] = static handle => new SunRaysEffect(handle),
        ["SurfaceAppearance"] = static handle => new SurfaceAppearance(handle),
        ["SurfaceGui"] = static handle => new SurfaceGui(handle),
        ["SurfaceLight"] = static handle => new SurfaceLight(handle),
        ["SyntaxHighlighter"] = static handle => new SyntaxHighlighter(handle),
        ["TaskScheduler"] = static handle => new TaskScheduler(handle),
        ["Team"] = static handle => new Team(handle),
        ["Teams"] = static handle => new Teams(handle),
        ["TeleportService"] = static handle => new TeleportService(handle),
        ["TemplateService"] = static handle => new TemplateService(handle),
        ["TemporalAntiAliasingEffect"] = static handle => new TemporalAntiAliasingEffect(handle),
        ["TerminalService"] = static handle => new TerminalService(handle),
        ["Terrain"] = static handle => new Terrain(handle),
        ["TextBox"] = static handle => new TextBox(handle),
        ["TextButton"] = static handle => new TextButton(handle),
        ["TextChatService"] = static handle => new TextChatService(handle),
        ["TextLabel"] = static handle => new TextLabel(handle),
        ["TextService"] = static handle => new TextService(handle),
        ["Texture"] = static handle => new Texture(handle),
        ["ToneMappingEffect"] = static handle => new ToneMappingEffect(handle),
        ["Tool"] = static handle => new Tool(handle),
        ["Torque2D"] = static handle => new Torque2D(handle),
        ["Trail"] = static handle => new Trail(handle),
        ["TremoloSoundEffect"] = static handle => new TremoloSoundEffect(handle),
        ["Trigger2D"] = static handle => new Trigger2D(handle),
        ["Tween"] = static handle => new Tween(handle),
        ["TweenService"] = static handle => new TweenService(handle),
        ["UIAspectRatioConstraint"] = static handle => new UIAspectRatioConstraint(handle),
        ["UIBackdrop"] = static handle => new UIBackdrop(handle),
        ["UIBase"] = static handle => new UIBase(handle),
        ["UIComponent"] = static handle => new UIComponent(handle),
        ["UICorner"] = static handle => new UICorner(handle),
        ["UIDragDetector"] = static handle => new UIDragDetector(handle),
        ["UIFlexItem"] = static handle => new UIFlexItem(handle),
        ["UIGradient"] = static handle => new UIGradient(handle),
        ["UIGridLayout"] = static handle => new UIGridLayout(handle),
        ["UIListLayout"] = static handle => new UIListLayout(handle),
        ["UIMagnifier"] = static handle => new UIMagnifier(handle),
        ["UIMotionBlur"] = static handle => new UIMotionBlur(handle),
        ["UIPadding"] = static handle => new UIPadding(handle),
        ["UIScaleDetector"] = static handle => new UIScaleDetector(handle),
        ["UIShader"] = static handle => new UIShader(handle),
        ["UIShadow"] = static handle => new UIShadow(handle),
        ["UISizeConstraint"] = static handle => new UISizeConstraint(handle),
        ["UISquircle"] = static handle => new UISquircle(handle),
        ["UIStroke"] = static handle => new UIStroke(handle),
        ["UnionOperation"] = static handle => new UnionOperation(handle),
        ["UniversalConstraint"] = static handle => new UniversalConstraint(handle),
        ["UnreliableRemoteEvent"] = static handle => new UnreliableRemoteEvent(handle),
        ["UpdateService"] = static handle => new UpdateService(handle),
        ["UserInputService"] = static handle => new UserInputService(handle),
        ["VRService"] = static handle => new VRService(handle),
        ["Vector2Value"] = static handle => new Vector2Value(handle),
        ["Vector3Value"] = static handle => new Vector3Value(handle),
        ["VectorForce"] = static handle => new VectorForce(handle),
        ["VectorForce2D"] = static handle => new VectorForce2D(handle),
        ["VehicleSeat"] = static handle => new VehicleSeat(handle),
        ["ViewportFrame"] = static handle => new ViewportFrame(handle),
        ["VignetteEffect"] = static handle => new VignetteEffect(handle),
        ["VolumetricFogEffect"] = static handle => new VolumetricFogEffect(handle),
        ["VolumetricLightEffect"] = static handle => new VolumetricLightEffect(handle),
        ["Water"] = static handle => new Water(handle),
        ["WaterCompartment"] = static handle => new WaterCompartment(handle),
        ["WeatherEffect"] = static handle => new WeatherEffect(handle),
        ["WebStreamClient"] = static handle => new WebStreamClient(handle),
        ["WebviewService"] = static handle => new WebviewService(handle),
        ["Weld"] = static handle => new Weld(handle),
        ["WeldConstraint"] = static handle => new WeldConstraint(handle),
        ["WeldConstraint2D"] = static handle => new WeldConstraint2D(handle),
        ["Window"] = static handle => new Window(handle),
        ["WindowService"] = static handle => new WindowService(handle),
        ["Wire"] = static handle => new Wire(handle),
        ["Workspace"] = static handle => new Workspace(handle),
        ["Workspace2D"] = static handle => new Workspace2D(handle),
        ["World2D"] = static handle => new World2D(handle),
        ["ZipService"] = static handle => new ZipService(handle),
    };
    internal static readonly Dictionary<string, Func<LuaReference, LuaObject>> Datatypes = new()
    {
        ["Animated"] = static reference => new Animated(reference),
        ["Axes"] = static reference => new Axes(reference),
        ["BrickColor"] = static reference => new BrickColor(reference),
        ["ColorSequence"] = static reference => new ColorSequence(reference),
        ["ColorSequenceKeypoint"] = static reference => new ColorSequenceKeypoint(reference),
        ["Content"] = static reference => new Content(reference),
        ["DataStore"] = static reference => new DataStore(reference),
        ["DataStoreKeyInfo"] = static reference => new DataStoreKeyInfo(reference),
        ["DataStorePages"] = static reference => new DataStorePages(reference),
        ["DateTime"] = static reference => new DateTime(reference),
        ["DockWidgetPluginGuiInfo"] = static reference => new DockWidgetPluginGuiInfo(reference),
        ["Faces"] = static reference => new Faces(reference),
        ["Font"] = static reference => new Font(reference),
        ["InstanceHandle"] = static reference => new InstanceHandle(reference),
        ["NumberSequence"] = static reference => new NumberSequence(reference),
        ["NumberSequenceKeypoint"] = static reference => new NumberSequenceKeypoint(reference),
        ["OverlapParams"] = static reference => new OverlapParams(reference),
        ["Path2DControlPoint"] = static reference => new Path2DControlPoint(reference),
        ["PathWaypoint"] = static reference => new PathWaypoint(reference),
        ["PhysicalProperties"] = static reference => new PhysicalProperties(reference),
        ["Quaternion"] = static reference => new Quaternion(reference),
        ["Random"] = static reference => new Random(reference),
        ["Ray"] = static reference => new Ray(reference),
        ["RaycastParams"] = static reference => new RaycastParams(reference),
        ["RaycastResult"] = static reference => new RaycastResult(reference),
        ["Region3"] = static reference => new Region3(reference),
        ["Region3int16"] = static reference => new Region3int16(reference),
        ["SecurityCapabilities"] = static reference => new SecurityCapabilities(reference),
        ["Spline"] = static reference => new Spline(reference),
        ["TerrainRegion"] = static reference => new TerrainRegion(reference),
        ["TweenInfo"] = static reference => new TweenInfo(reference),
        ["UniqueId"] = static reference => new UniqueId(reference),
        ["Vector2int16"] = static reference => new Vector2int16(reference),
        ["Vector3int16"] = static reference => new Vector3int16(reference),
    };
    internal const string Aliases = "global using DateTime = Kinemium.DateTime;\nglobal using Enum = Kinemium.Enum;\nglobal using Path = Kinemium.Path;\nglobal using Random = Kinemium.Random;\nglobal using TaskScheduler = Kinemium.TaskScheduler;\n";
}
