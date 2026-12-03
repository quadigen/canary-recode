package engine_enums


Register_Default_Enums :: proc(registry: ^Registry) {
	Register_Reflected_Enum(registry, "AccessModifierType", AccessModifierType)
	Register_Reflected_Enum(registry, "AccessoryType", AccessoryType)
	Register_Reflected_Enum(registry, "ActionOnAutoResumeSync", ActionOnAutoResumeSync)
	Register_Reflected_Enum(registry, "ActionOnStopSync", ActionOnStopSync)
	Register_Reflected_Enum(registry, "ActionType", ActionType)
	Register_Reflected_Enum(registry, "ActuatorRelativeTo", ActuatorRelativeTo)
	Register_Reflected_Enum(registry, "ActuatorType", ActuatorType)
	Register_Reflected_Enum(registry, "AdAvailabilityResult", AdAvailabilityResult)
	Register_Reflected_Enum(registry, "AdEventType", AdEventType)
	Register_Reflected_Enum(registry, "AdFormat", AdFormat)
	Register_Reflected_Enum(registry, "AdShape", AdShape)
	Register_Reflected_Enum(registry, "AdTeleportMethod", AdTeleportMethod)
	Register_Reflected_Enum(registry, "AdUIEventType", AdUIEventType)
	Register_Reflected_Enum(registry, "AdUIType", AdUIType)
	Register_Reflected_Enum(registry, "AdUnitStatus", AdUnitStatus)
	Register_Reflected_Enum(registry, "AdornCullingMode", AdornCullingMode)
	Register_Reflected_Enum(registry, "AdornShading", AdornShading)
	Register_Reflected_Enum(registry, "AlignType", AlignType)
	Register_Reflected_Enum(registry, "AlphaMode", AlphaMode)
	Register_Reflected_Enum(registry, "AnalyticsCustomFieldKeys", AnalyticsCustomFieldKeys)
	Register_Reflected_Enum(registry, "AnalyticsEconomyAction", AnalyticsEconomyAction)
	Register_Reflected_Enum(registry, "AnalyticsEconomyFlowType", AnalyticsEconomyFlowType)
	Register_Reflected_Enum(
		registry,
		"AnalyticsEconomyTransactionType",
		AnalyticsEconomyTransactionType,
	)
	Register_Reflected_Enum(registry, "AnalyticsLogLevel", AnalyticsLogLevel)
	Register_Reflected_Enum(registry, "AnalyticsProgressionStatus", AnalyticsProgressionStatus)
	Register_Reflected_Enum(registry, "AnalyticsProgressionType", AnalyticsProgressionType)
	Register_Reflected_Enum(registry, "AnimationClipFromVideoStatus", AnimationClipFromVideoStatus)
	Register_Reflected_Enum(
		registry,
		"AnimationNodeBlend2DInputMode",
		AnimationNodeBlend2DInputMode,
	)
	Register_Reflected_Enum(registry, "AnimationNodeInterruptible", AnimationNodeInterruptible)
	Register_Reflected_Enum(registry, "AnimationNodePlayMode", AnimationNodePlayMode)
	Register_Reflected_Enum(registry, "AnimationNodeTransitionType", AnimationNodeTransitionType)
	Register_Reflected_Enum(registry, "AnimationNodeType", AnimationNodeType)
	Register_Reflected_Enum(registry, "AnimationNodeWaitFor", AnimationNodeWaitFor)
	Register_Reflected_Enum(registry, "AnimationPriority", AnimationPriority)
	Register_Reflected_Enum(registry, "AnimatorRetargetingMode", AnimatorRetargetingMode)
	Register_Reflected_Enum(
		registry,
		"AnnotationChannelContentPreference",
		AnnotationChannelContentPreference,
	)
	Register_Reflected_Enum(registry, "AnnotationEditingMode", AnnotationEditingMode)
	Register_Reflected_Enum(
		registry,
		"AnnotationPlaceContentPreference",
		AnnotationPlaceContentPreference,
	)
	Register_Reflected_Enum(registry, "AnnotationRequestStatus", AnnotationRequestStatus)
	Register_Reflected_Enum(registry, "AnnotationRequestType", AnnotationRequestType)
	Register_Reflected_Enum(registry, "AppLifecycleManagerState", AppLifecycleManagerState)
	Register_Reflected_Enum(registry, "AppShellActionType", AppShellActionType)
	Register_Reflected_Enum(registry, "AppShellFeature", AppShellFeature)
	Register_Reflected_Enum(registry, "UIScaleDetectorScaleStyle", UIScaleDetectorScaleStyle)
	Register_Reflected_Enum(registry, "UIScaleDetectorResponseStyle", UIScaleDetectorResponseStyle)
	Register_Reflected_Enum(registry, "AppUpdateStatus", AppUpdateStatus)
	Register_Reflected_Enum(registry, "ApplyStrokeMode", ApplyStrokeMode)
	Register_Reflected_Enum(registry, "AspectType", AspectType)
	Register_Reflected_Enum(registry, "AssetCreatorType", AssetCreatorType)
	Register_Reflected_Enum(registry, "AssetFetchStatus", AssetFetchStatus)
	Register_Reflected_Enum(registry, "AssetType", AssetType)
	Register_Reflected_Enum(registry, "AssetTypeVerification", AssetTypeVerification)
	Register_Reflected_Enum(registry, "AudioApiRollout", AudioApiRollout)
	Register_Reflected_Enum(registry, "AudioChannelLayout", AudioChannelLayout)
	Register_Reflected_Enum(registry, "AudioFilterType", AudioFilterType)
	Register_Reflected_Enum(registry, "AudioSimulationFidelity", AudioSimulationFidelity)
	Register_Reflected_Enum(registry, "AudioSubType", AudioSubType)
	Register_Reflected_Enum(registry, "AudioWindowSize", AudioWindowSize)
	Register_Reflected_Enum(registry, "AuthorityMode", AuthorityMode)
	Register_Reflected_Enum(registry, "AutoIndentRule", AutoIndentRule)
	Register_Reflected_Enum(registry, "AutomaticSize", AutomaticSize)
	Register_Reflected_Enum(registry, "AvatarAssetType", AvatarAssetType)
	Register_Reflected_Enum(registry, "AvatarChatServiceFeature", AvatarChatServiceFeature)
	Register_Reflected_Enum(registry, "AvatarContextMenuOption", AvatarContextMenuOption)
	Register_Reflected_Enum(registry, "AvatarGenerationError", AvatarGenerationError)
	Register_Reflected_Enum(registry, "AvatarItemType", AvatarItemType)
	Register_Reflected_Enum(registry, "Dimension", Dimension)
	Register_Reflected_Enum(registry, "AvatarPromptResult", AvatarPromptResult)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsAccessoryLimitMethod",
		AvatarSettingsAccessoryLimitMethod,
	)
	Register_Reflected_Enum(registry, "AvatarSettingsAccessoryMode", AvatarSettingsAccessoryMode)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsAnimationClipsMode",
		AvatarSettingsAnimationClipsMode,
	)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsAnimationPacksMode",
		AvatarSettingsAnimationPacksMode,
	)
	Register_Reflected_Enum(registry, "AvatarSettingsAppearanceMode", AvatarSettingsAppearanceMode)
	Register_Reflected_Enum(registry, "AvatarSettingsBuildMode", AvatarSettingsBuildMode)
	Register_Reflected_Enum(registry, "AvatarSettingsClothingMode", AvatarSettingsClothingMode)
	Register_Reflected_Enum(registry, "AvatarSettingsCollisionMode", AvatarSettingsCollisionMode)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsCustomAccessoryMode",
		AvatarSettingsCustomAccessoryMode,
	)
	Register_Reflected_Enum(registry, "AvatarSettingsCustomBodyType", AvatarSettingsCustomBodyType)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsCustomClothingMode",
		AvatarSettingsCustomClothingMode,
	)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsHitAndTouchDetectionMode",
		AvatarSettingsHitAndTouchDetectionMode,
	)
	Register_Reflected_Enum(registry, "AvatarSettingsJumpMode", AvatarSettingsJumpMode)
	Register_Reflected_Enum(
		registry,
		"AvatarSettingsLegacyCollisionMode",
		AvatarSettingsLegacyCollisionMode,
	)
	Register_Reflected_Enum(registry, "AvatarSettingsScaleMode", AvatarSettingsScaleMode)
	Register_Reflected_Enum(
		registry,
		"AvatarThumbnailCustomizationType",
		AvatarThumbnailCustomizationType,
	)
	Register_Reflected_Enum(registry, "AvatarUnificationMode", AvatarUnificationMode)
	Register_Reflected_Enum(registry, "Axis", Axis)
	Register_Reflected_Enum(registry, "BenefitType", BenefitType)
	Register_Reflected_Enum(registry, "BinType", BinType)
	Register_Reflected_Enum(registry, "BodyPart", BodyPart)
	Register_Reflected_Enum(registry, "BodyPartR15", BodyPartR15)
	Register_Reflected_Enum(registry, "BorderMode", BorderMode)
	Register_Reflected_Enum(registry, "BorderStrokePosition", BorderStrokePosition)
	Register_Reflected_Enum(registry, "BreakReason", BreakReason)
	Register_Reflected_Enum(registry, "BreakpointRemoveReason", BreakpointRemoveReason)
	Register_Reflected_Enum(registry, "BulkMoveMode", BulkMoveMode)
	Register_Reflected_Enum(registry, "BundleType", BundleType)
	Register_Reflected_Enum(registry, "Button", Button)
	Register_Reflected_Enum(registry, "CageType", CageType)
	Register_Reflected_Enum(registry, "CameraMode", CameraMode)
	Register_Reflected_Enum(registry, "CameraPanMode", CameraPanMode)
	Register_Reflected_Enum(registry, "CameraSpeedAdjustBinding", CameraSpeedAdjustBinding)
	Register_Reflected_Enum(registry, "CaptureGalleryPermission", CaptureGalleryPermission)
	Register_Reflected_Enum(registry, "CaptureType", CaptureType)
	Register_Reflected_Enum(registry, "CellBlock", CellBlock)
	Register_Reflected_Enum(registry, "CellMaterial", CellMaterial)
	Register_Reflected_Enum(registry, "CellOrientation", CellOrientation)
	Register_Reflected_Enum(registry, "CenterDialogType", CenterDialogType)
	Register_Reflected_Enum(registry, "CharacterControlMode", CharacterControlMode)
	Register_Reflected_Enum(registry, "ChatCallbackType", ChatCallbackType)
	Register_Reflected_Enum(registry, "ChatColor", ChatColor)
	Register_Reflected_Enum(registry, "ChatMode", ChatMode)
	Register_Reflected_Enum(registry, "ChatPrivacyMode", ChatPrivacyMode)
	Register_Reflected_Enum(registry, "ChatRestrictionStatus", ChatRestrictionStatus)
	Register_Reflected_Enum(registry, "ChatStyle", ChatStyle)
	Register_Reflected_Enum(registry, "ChatVersion", ChatVersion)
	Register_Reflected_Enum(registry, "ClientAnimatorThrottlingMode", ClientAnimatorThrottlingMode)
	Register_Reflected_Enum(registry, "CloseReason", CloseReason)
	Register_Reflected_Enum(registry, "ClothType", ClothType)
	Register_Reflected_Enum(registry, "CollaboratorStatus", CollaboratorStatus)
	Register_Reflected_Enum(registry, "CollisionFidelity", CollisionFidelity)
	Register_Reflected_Enum(registry, "CommandPermission", CommandPermission)
	Register_Reflected_Enum(registry, "CompileTarget", CompileTarget)
	Register_Reflected_Enum(registry, "CompletionAcceptanceBehavior", CompletionAcceptanceBehavior)
	Register_Reflected_Enum(registry, "CompletionItemKind", CompletionItemKind)
	Register_Reflected_Enum(registry, "CompletionItemTag", CompletionItemTag)
	Register_Reflected_Enum(registry, "CompletionTriggerKind", CompletionTriggerKind)
	Register_Reflected_Enum(registry, "CompositeValueCurveType", CompositeValueCurveType)
	Register_Reflected_Enum(registry, "CompressionAlgorithm", CompressionAlgorithm)
	Register_Reflected_Enum(registry, "ComputerCameraMovementMode", ComputerCameraMovementMode)
	Register_Reflected_Enum(registry, "ComputerMovementMode", ComputerMovementMode)
	Register_Reflected_Enum(registry, "ConfigSnapshotErrorState", ConfigSnapshotErrorState)
	Register_Reflected_Enum(registry, "ConnectionError", ConnectionError)
	Register_Reflected_Enum(registry, "ConnectionState", ConnectionState)
	Register_Reflected_Enum(registry, "ContentSourceType", ContentSourceType)
	Register_Reflected_Enum(registry, "ContextActionPriority", ContextActionPriority)
	Register_Reflected_Enum(registry, "ContextActionResult", ContextActionResult)
	Register_Reflected_Enum(registry, "ControlMode", ControlMode)
	Register_Reflected_Enum(registry, "CoreGuiType", CoreGuiType)
	Register_Reflected_Enum(registry, "CreateAssetResult", CreateAssetResult)
	Register_Reflected_Enum(registry, "CreateOutfitFailure", CreateOutfitFailure)
	Register_Reflected_Enum(registry, "CreatorType", CreatorType)
	Register_Reflected_Enum(registry, "CreatorTypeFilter", CreatorTypeFilter)
	Register_Reflected_Enum(registry, "CustomCameraMode", CustomCameraMode)
	Register_Reflected_Enum(registry, "DataStoreRequestType", DataStoreRequestType)
	Register_Reflected_Enum(registry, "DebuggerEndReason", DebuggerEndReason)
	Register_Reflected_Enum(registry, "DebuggerExceptionBreakMode", DebuggerExceptionBreakMode)
	Register_Reflected_Enum(registry, "DebuggerFrameType", DebuggerFrameType)
	Register_Reflected_Enum(registry, "DebuggerPauseReason", DebuggerPauseReason)
	Register_Reflected_Enum(registry, "DebuggerStatus", DebuggerStatus)
	Register_Reflected_Enum(registry, "DefaultScriptSyncFileType", DefaultScriptSyncFileType)
	Register_Reflected_Enum(registry, "DevCameraOcclusionMode", DevCameraOcclusionMode)
	Register_Reflected_Enum(
		registry,
		"DevComputerCameraMovementMode",
		DevComputerCameraMovementMode,
	)
	Register_Reflected_Enum(registry, "DevComputerMovementMode", DevComputerMovementMode)
	Register_Reflected_Enum(registry, "DevTouchCameraMovementMode", DevTouchCameraMovementMode)
	Register_Reflected_Enum(registry, "DevTouchMovementMode", DevTouchMovementMode)
	Register_Reflected_Enum(registry, "DeveloperMemoryTag", DeveloperMemoryTag)
	Register_Reflected_Enum(registry, "DeviceFeatureType", DeviceFeatureType)
	Register_Reflected_Enum(registry, "DeviceForm", DeviceForm)
	Register_Reflected_Enum(registry, "DeviceLevel", DeviceLevel)
	Register_Reflected_Enum(registry, "DeviceType", DeviceType)
	Register_Reflected_Enum(registry, "DialogBehaviorType", DialogBehaviorType)
	Register_Reflected_Enum(registry, "DialogPurpose", DialogPurpose)
	Register_Reflected_Enum(registry, "DialogTone", DialogTone)
	Register_Reflected_Enum(registry, "DisplaySize", DisplaySize)
	Register_Reflected_Enum(registry, "DominantAxis", DominantAxis)
	Register_Reflected_Enum(registry, "DraftStatusCode", DraftStatusCode)
	Register_Reflected_Enum(registry, "DragDetectorDragStyle", DragDetectorDragStyle)
	Register_Reflected_Enum(registry, "DragDetectorPermissionPolicy", DragDetectorPermissionPolicy)
	Register_Reflected_Enum(registry, "DragDetectorResponseStyle", DragDetectorResponseStyle)
	Register_Reflected_Enum(registry, "DraggerCoordinateSpace", DraggerCoordinateSpace)
	Register_Reflected_Enum(registry, "DraggerMovementMode", DraggerMovementMode)
	Register_Reflected_Enum(registry, "DraggingScrollBar", DraggingScrollBar)
	Register_Reflected_Enum(registry, "EasingStyle", EasingStyle)
	Register_Reflected_Enum(registry, "EditableStatus", EditableStatus)
	Register_Reflected_Enum(registry, "ElasticBehavior", ElasticBehavior)
	Register_Reflected_Enum(registry, "environmentalPhysicsThrottle", environmentalPhysicsThrottle)
	Register_Reflected_Enum(registry, "ExperienceAuthScope", ExperienceAuthScope)
	Register_Reflected_Enum(registry, "ExperienceEventStatus", ExperienceEventStatus)
	Register_Reflected_Enum(
		registry,
		"ExperienceStateCaptureSelectionMode",
		ExperienceStateCaptureSelectionMode,
	)
	Register_Reflected_Enum(
		registry,
		"ExperienceStateRecordingLoadMode",
		ExperienceStateRecordingLoadMode,
	)
	Register_Reflected_Enum(
		registry,
		"ExperienceStateRecordingLoadSourceType",
		ExperienceStateRecordingLoadSourceType,
	)
	Register_Reflected_Enum(
		registry,
		"ExperienceStateRecordingPlaybackMode",
		ExperienceStateRecordingPlaybackMode,
	)
	Register_Reflected_Enum(registry, "ExplosionType", ExplosionType)
	Register_Reflected_Enum(registry, "FACSDataLod", FACSDataLod)
	Register_Reflected_Enum(
		registry,
		"FacialAgeEstimationResultType",
		FacialAgeEstimationResultType,
	)
	Register_Reflected_Enum(
		registry,
		"FacialAnimationStreamingState",
		FacialAnimationStreamingState,
	)
	Register_Reflected_Enum(registry, "FacsActionUnit", FacsActionUnit)
	Register_Reflected_Enum(
		registry,
		"FeatureRestrictionAbuseVector",
		FeatureRestrictionAbuseVector,
	)
	Register_Reflected_Enum(registry, "FieldOfViewMode", FieldOfViewMode)
	Register_Reflected_Enum(registry, "FillDirection", FillDirection)
	Register_Reflected_Enum(registry, "FilterErrorType", FilterErrorType)
	Register_Reflected_Enum(registry, "FilterResult", FilterResult)
	Register_Reflected_Enum(registry, "FilterType", FilterType)
	Register_Reflected_Enum(registry, "FinishRecordingOperation", FinishRecordingOperation)
	Register_Reflected_Enum(registry, "FluidFidelity", FluidFidelity)
	Register_Reflected_Enum(registry, "FluidForces", FluidForces)
	Register_Reflected_Enum(registry, "AerodynamicsMode", AerodynamicsMode)
	Register_Reflected_Enum(registry, "AerodynamicsAtmosphere", AerodynamicsAtmosphere)
	Register_Reflected_Enum(registry, "AerodynamicsNormalAxis", AerodynamicsNormalAxis)
	Register_Reflected_Enum(registry, "Font", Font)
	Register_Reflected_Enum(registry, "FontSize", FontSize)
	Register_Reflected_Enum(registry, "FontStyle", FontStyle)
	Register_Reflected_Enum(registry, "FontWeight", FontWeight)
	Register_Reflected_Enum(registry, "ForceLimitMode", ForceLimitMode)
	Register_Reflected_Enum(registry, "FormFactor", FormFactor)
	Register_Reflected_Enum(registry, "FrameStyle", FrameStyle)
	Register_Reflected_Enum(registry, "FramerateManagerMode", FramerateManagerMode)
	Register_Reflected_Enum(registry, "FriendRequestEvent", FriendRequestEvent)
	Register_Reflected_Enum(registry, "FriendStatus", FriendStatus)
	Register_Reflected_Enum(registry, "FunctionalTestResult", FunctionalTestResult)
	Register_Reflected_Enum(registry, "GamepadType", GamepadType)
	Register_Reflected_Enum(registry, "GearGenreSetting", GearGenreSetting)
	Register_Reflected_Enum(registry, "GearType", GearType)
	Register_Reflected_Enum(registry, "Genre", Genre)
	Register_Reflected_Enum(registry, "GraphicsMode", GraphicsMode)
	Register_Reflected_Enum(registry, "GraphicsOptimizationMode", GraphicsOptimizationMode)
	Register_Reflected_Enum(registry, "GroupMembershipStatus", GroupMembershipStatus)
	Register_Reflected_Enum(registry, "GuiState", GuiState)
	Register_Reflected_Enum(registry, "GuiType", GuiType)
	Register_Reflected_Enum(registry, "HandRigDescriptionSide", HandRigDescriptionSide)
	Register_Reflected_Enum(registry, "HandlesStyle", HandlesStyle)
	Register_Reflected_Enum(registry, "HapticEffectType", HapticEffectType)
	Register_Reflected_Enum(registry, "HashAlgorithm", HashAlgorithm)
	Register_Reflected_Enum(registry, "HighlightDepthMode", HighlightDepthMode)
	Register_Reflected_Enum(registry, "HorizontalAlignment", HorizontalAlignment)
	Register_Reflected_Enum(registry, "HoverAnimateSpeed", HoverAnimateSpeed)
	Register_Reflected_Enum(registry, "HttpCachePolicy", HttpCachePolicy)
	Register_Reflected_Enum(registry, "HttpCompression", HttpCompression)
	Register_Reflected_Enum(registry, "HttpContentType", HttpContentType)
	Register_Reflected_Enum(registry, "HttpError", HttpError)
	Register_Reflected_Enum(registry, "HttpRequestType", HttpRequestType)
	Register_Reflected_Enum(registry, "HumanoidCollisionType", HumanoidCollisionType)
	Register_Reflected_Enum(registry, "HumanoidDisplayDistanceType", HumanoidDisplayDistanceType)
	Register_Reflected_Enum(registry, "HumanoidHealthDisplayType", HumanoidHealthDisplayType)
	Register_Reflected_Enum(registry, "HumanoidStateType", HumanoidStateType)
	Register_Reflected_Enum(registry, "IKCollisionsMode", IKCollisionsMode)
	Register_Reflected_Enum(registry, "IKControlConstraintSupport", IKControlConstraintSupport)
	Register_Reflected_Enum(registry, "IKControlType", IKControlType)
	Register_Reflected_Enum(registry, "IXPLoadingStatus", IXPLoadingStatus)
	Register_Reflected_Enum(registry, "AntiAliasing", AntiAliasing)
	Register_Reflected_Enum(registry, "ImageAlphaType", ImageAlphaType)
	Register_Reflected_Enum(registry, "ImageCombineType", ImageCombineType)
	Register_Reflected_Enum(registry, "InOut", InOut)
	Register_Reflected_Enum(registry, "InfoType", InfoType)
	Register_Reflected_Enum(registry, "InitialDockState", InitialDockState)
	Register_Reflected_Enum(registry, "InputActionType", InputActionType)
	Register_Reflected_Enum(registry, "InputType", InputType)
	Register_Reflected_Enum(
		registry,
		"IntermediateMeshGenerationResult",
		IntermediateMeshGenerationResult,
	)
	Register_Reflected_Enum(registry, "InterpolationThrottlingMode", InterpolationThrottlingMode)
	Register_Reflected_Enum(registry, "InviteState", InviteState)
	Register_Reflected_Enum(registry, "ItemLineAlignment", ItemLineAlignment)
	Register_Reflected_Enum(registry, "JoinSource", JoinSource)
	Register_Reflected_Enum(registry, "JointCreationMode", JointCreationMode)
	Register_Reflected_Enum(registry, "KeyInterpolationMode", KeyInterpolationMode)
	Register_Reflected_Enum(registry, "KeywordFilterType", KeywordFilterType)
	Register_Reflected_Enum(registry, "Language", Language)
	Register_Reflected_Enum(registry, "LeftRight", LeftRight)
	Register_Reflected_Enum(registry, "LexemeType", LexemeType)
	Register_Reflected_Enum(registry, "LightingStyle", LightingStyle)
	Register_Reflected_Enum(registry, "QualityPreset", QualityPreset)
	Register_Reflected_Enum(registry, "ShadowType", ShadowType)
	Register_Reflected_Enum(registry, "Limb", Limb)
	Register_Reflected_Enum(registry, "LineJoinMode", LineJoinMode)
	Register_Reflected_Enum(registry, "ListDisplayMode", ListDisplayMode)
	Register_Reflected_Enum(registry, "ListenerLocation", ListenerLocation)
	Register_Reflected_Enum(registry, "ListenerType", ListenerType)
	Register_Reflected_Enum(
		registry,
		"LiveEditingAtomicUpdateResponse",
		LiveEditingAtomicUpdateResponse,
	)
	Register_Reflected_Enum(
		registry,
		"LiveEditingBroadcastMessageType",
		LiveEditingBroadcastMessageType,
	)
	Register_Reflected_Enum(registry, "LoadCharacterLayeredClothing", LoadCharacterLayeredClothing)
	Register_Reflected_Enum(registry, "LoadDynamicHeads", LoadDynamicHeads)
	Register_Reflected_Enum(registry, "LocationType", LocationType)
	Register_Reflected_Enum(registry, "LuauTypeCheckMode", LuauTypeCheckMode)
	Register_Reflected_Enum(registry, "MakeupType", MakeupType)
	Register_Reflected_Enum(
		registry,
		"MarketplaceBulkPurchasePromptStatus",
		MarketplaceBulkPurchasePromptStatus,
	)
	Register_Reflected_Enum(registry, "MarketplaceProductType", MarketplaceProductType)
	Register_Reflected_Enum(registry, "MarkupKind", MarkupKind)
	Register_Reflected_Enum(registry, "MatchmakingType", MatchmakingType)
	Register_Reflected_Enum(registry, "MaterialPattern", MaterialPattern)
	Register_Reflected_Enum(registry, "MembershipType", MembershipType)
	Register_Reflected_Enum(registry, "MeshAttribute", MeshAttribute)
	Register_Reflected_Enum(registry, "MeshPartDetailLevel", MeshPartDetailLevel)
	Register_Reflected_Enum(registry, "MeshPartHeadsAndAccessories", MeshPartHeadsAndAccessories)
	Register_Reflected_Enum(registry, "MeshScaleUnit", MeshScaleUnit)
	Register_Reflected_Enum(registry, "MeshType", MeshType)
	Register_Reflected_Enum(registry, "MessageType", MessageType)
	Register_Reflected_Enum(registry, "ModelLevelOfDetail", ModelLevelOfDetail)
	Register_Reflected_Enum(registry, "ModelStreamingBehavior", ModelStreamingBehavior)
	Register_Reflected_Enum(registry, "ModelStreamingMode", ModelStreamingMode)
	Register_Reflected_Enum(registry, "ModerationResultCategory", ModerationResultCategory)
	Register_Reflected_Enum(registry, "ModerationResultLabel", ModerationResultLabel)
	Register_Reflected_Enum(registry, "ModerationStatus", ModerationStatus)
	Register_Reflected_Enum(registry, "ModifierKey", ModifierKey)
	Register_Reflected_Enum(registry, "MouseBehavior", MouseBehavior)
	Register_Reflected_Enum(registry, "MoveState", MoveState)
	Register_Reflected_Enum(
		registry,
		"MoverConstraintRootBehaviorMode",
		MoverConstraintRootBehaviorMode,
	)
	Register_Reflected_Enum(registry, "MuteState", MuteState)
	Register_Reflected_Enum(registry, "NameOcclusion", NameOcclusion)
	Register_Reflected_Enum(registry, "NegateOperationHiddenHistory", NegateOperationHiddenHistory)
	Register_Reflected_Enum(registry, "NetworkStatus", NetworkStatus)
	Register_Reflected_Enum(registry, "NetworkOwnership", NetworkOwnership)
	Register_Reflected_Enum(registry, "NoiseType", NoiseType)
	Register_Reflected_Enum(registry, "NormalId", NormalId)
	Register_Reflected_Enum(registry, "NotificationButtonType", NotificationButtonType)
	Register_Reflected_Enum(registry, "OperationType", OperationType)
	Register_Reflected_Enum(registry, "OrientationAlignmentMode", OrientationAlignmentMode)
	Register_Reflected_Enum(registry, "OutfitSource", OutfitSource)
	Register_Reflected_Enum(registry, "OutfitType", OutfitType)
	Register_Reflected_Enum(registry, "OutputLayoutMode", OutputLayoutMode)
	Register_Reflected_Enum(registry, "OverrideMouseIconBehavior", OverrideMouseIconBehavior)
	Register_Reflected_Enum(registry, "PackagePermission", PackagePermission)
	Register_Reflected_Enum(registry, "PartType", PartType)
	Register_Reflected_Enum(registry, "ParticleEmitterShape", ParticleEmitterShape)
	Register_Reflected_Enum(registry, "ParticleEmitterShapeInOut", ParticleEmitterShapeInOut)
	Register_Reflected_Enum(registry, "ParticleEmitterShapeStyle", ParticleEmitterShapeStyle)
	Register_Reflected_Enum(registry, "ParticleEmitter2DEmissionMode", ParticleEmitter2DEmissionMode)
	Register_Reflected_Enum(registry, "ParticleFlipbookLayout", ParticleFlipbookLayout)
	Register_Reflected_Enum(registry, "ParticleFlipbookMode", ParticleFlipbookMode)
	Register_Reflected_Enum(
		registry,
		"ParticleFlipbookTextureCompatible",
		ParticleFlipbookTextureCompatible,
	)
	Register_Reflected_Enum(registry, "ParticleOrientation", ParticleOrientation)
	Register_Reflected_Enum(registry, "PathStatus", PathStatus)
	Register_Reflected_Enum(registry, "PathWaypointAction", PathWaypointAction)
	Register_Reflected_Enum(registry, "PathfindingUseImprovedSearch", PathfindingUseImprovedSearch)
	Register_Reflected_Enum(registry, "PeoplePageLayout", PeoplePageLayout)
	Register_Reflected_Enum(registry, "PerformanceOverlayMode", PerformanceOverlayMode)
	Register_Reflected_Enum(registry, "PermissionLevelShown", PermissionLevelShown)
	Register_Reflected_Enum(registry, "PhysicsSimulationRate", PhysicsSimulationRate)
	Register_Reflected_Enum(registry, "PhysicsSteppingMethod", PhysicsSteppingMethod)
	Register_Reflected_Enum(registry, "PlaceContentPreference", PlaceContentPreference)
	Register_Reflected_Enum(registry, "PlacePublishType", PlacePublishType)
	Register_Reflected_Enum(registry, "Platform", Platform)
	Register_Reflected_Enum(registry, "PlaybackState", PlaybackState)
	Register_Reflected_Enum(registry, "PlayerActions", PlayerActions)
	Register_Reflected_Enum(
		registry,
		"PlayerCharacterDestroyBehavior",
		PlayerCharacterDestroyBehavior,
	)
	Register_Reflected_Enum(registry, "PlayerChatType", PlayerChatType)
	Register_Reflected_Enum(registry, "PlayerDataErrorState", PlayerDataErrorState)
	Register_Reflected_Enum(
		registry,
		"PlayerDataLoadFailureBehavior",
		PlayerDataLoadFailureBehavior,
	)
	Register_Reflected_Enum(registry, "PlayerExitReason", PlayerExitReason)
	Register_Reflected_Enum(registry, "PoseEasingDirection", PoseEasingDirection)
	Register_Reflected_Enum(registry, "PoseEasingStyle", PoseEasingStyle)
	Register_Reflected_Enum(registry, "PositionAlignmentMode", PositionAlignmentMode)
	Register_Reflected_Enum(registry, "PredictionMode", PredictionMode)
	Register_Reflected_Enum(registry, "PredictionStatus", PredictionStatus)
	Register_Reflected_Enum(registry, "PreferredInput", PreferredInput)
	Register_Reflected_Enum(registry, "PreferredTextSize", PreferredTextSize)
	Register_Reflected_Enum(registry, "PrimalPhysicsSolver", PrimalPhysicsSolver)
	Register_Reflected_Enum(registry, "PrimitiveType", PrimitiveType)
	Register_Reflected_Enum(registry, "PrivilegeType", PrivilegeType)
	Register_Reflected_Enum(registry, "ProductLocationRestriction", ProductLocationRestriction)
	Register_Reflected_Enum(registry, "ProductPurchaseChannel", ProductPurchaseChannel)
	Register_Reflected_Enum(registry, "ProductPurchaseDecision", ProductPurchaseDecision)
	Register_Reflected_Enum(registry, "PromptCreateAssetResult", PromptCreateAssetResult)
	Register_Reflected_Enum(registry, "PromptCreateAvatarResult", PromptCreateAvatarResult)
	Register_Reflected_Enum(
		registry,
		"PromptExperienceDetailsResult",
		PromptExperienceDetailsResult,
	)
	Register_Reflected_Enum(registry, "PromptLinkSharingResult", PromptLinkSharingResult)
	Register_Reflected_Enum(registry, "PromptPublishAssetResult", PromptPublishAssetResult)
	Register_Reflected_Enum(registry, "PropertyStatus", PropertyStatus)
	Register_Reflected_Enum(registry, "ProximityPromptExclusivity", ProximityPromptExclusivity)
	Register_Reflected_Enum(registry, "ProximityPromptInputType", ProximityPromptInputType)
	Register_Reflected_Enum(registry, "ProximityPromptStyle", ProximityPromptStyle)
	Register_Reflected_Enum(registry, "QualityLevel", QualityLevel)
	Register_Reflected_Enum(registry, "R15CollisionType", R15CollisionType)
	Register_Reflected_Enum(registry, "RaycastFilterType", RaycastFilterType)
	Register_Reflected_Enum(
		registry,
		"ReadCapturesFromGalleryResult",
		ReadCapturesFromGalleryResult,
	)
	Register_Reflected_Enum(registry, "RecommendationActionType", RecommendationActionType)
	Register_Reflected_Enum(
		registry,
		"RecommendationDepartureIntent",
		RecommendationDepartureIntent,
	)
	Register_Reflected_Enum(registry, "RecommendationImpressionType", RecommendationImpressionType)
	Register_Reflected_Enum(
		registry,
		"RecommendationItemContentType",
		RecommendationItemContentType,
	)
	Register_Reflected_Enum(registry, "RecommendationItemVisibility", RecommendationItemVisibility)
	Register_Reflected_Enum(registry, "RejectCharacterDeletions", RejectCharacterDeletions)
	Register_Reflected_Enum(registry, "RenderFidelity", RenderFidelity)
	Register_Reflected_Enum(registry, "RenderPriority", RenderPriority)
	Register_Reflected_Enum(
		registry,
		"RenderingCacheOptimizationMode",
		RenderingCacheOptimizationMode,
	)
	Register_Reflected_Enum(
		registry,
		"RenderingTestComparisonMethod",
		RenderingTestComparisonMethod,
	)
	Register_Reflected_Enum(
		registry,
		"ReplicateInstanceDestroySetting",
		ReplicateInstanceDestroySetting,
	)
	Register_Reflected_Enum(registry, "ResamplerMode", ResamplerMode)
	Register_Reflected_Enum(registry, "ReservedHighlightId", ReservedHighlightId)
	Register_Reflected_Enum(registry, "RestPose", RestPose)
	Register_Reflected_Enum(registry, "RestPoseModel", RestPoseModel)
	Register_Reflected_Enum(registry, "ReturnKeyType", ReturnKeyType)
	Register_Reflected_Enum(registry, "ReverbType", ReverbType)
	Register_Reflected_Enum(registry, "ReviewableContentState", ReviewableContentState)
	Register_Reflected_Enum(registry, "RibbonTool", RibbonTool)
	Register_Reflected_Enum(registry, "RigLabel", RigLabel)
	Register_Reflected_Enum(registry, "RigScale", RigScale)
	Register_Reflected_Enum(registry, "RigType", RigType)
	Register_Reflected_Enum(registry, "RollOffMode", RollOffMode)
	Register_Reflected_Enum(registry, "RolloutState", RolloutState)
	Register_Reflected_Enum(registry, "RotationOrder", RotationOrder)
	Register_Reflected_Enum(registry, "RotationType", RotationType)
	Register_Reflected_Enum(registry, "RsvpStatus", RsvpStatus)
	Register_Reflected_Enum(registry, "RtlTextSupport", RtlTextSupport)
	Register_Reflected_Enum(registry, "RunContext", RunContext)
	Register_Reflected_Enum(registry, "RunState", RunState)
	Register_Reflected_Enum(registry, "RuntimeUndoBehavior", RuntimeUndoBehavior)
	Register_Reflected_Enum(registry, "SafeAreaCompatibility", SafeAreaCompatibility)
	Register_Reflected_Enum(registry, "SalesTypeFilter", SalesTypeFilter)
	Register_Reflected_Enum(registry, "SandboxedInstanceMode", SandboxedInstanceMode)
	Register_Reflected_Enum(
		registry,
		"SaveAvatarThumbnailCustomizationFailure",
		SaveAvatarThumbnailCustomizationFailure,
	)
	Register_Reflected_Enum(registry, "SaveFilter", SaveFilter)
	Register_Reflected_Enum(registry, "SavedQualitySetting", SavedQualitySetting)
	Register_Reflected_Enum(registry, "ScaleType", ScaleType)
	Register_Reflected_Enum(registry, "ResampleMode", ResampleMode)
	Register_Reflected_Enum(registry, "ScopeCheckResult", ScopeCheckResult)
	Register_Reflected_Enum(registry, "ScreenInsets", ScreenInsets)
	Register_Reflected_Enum(registry, "ScreenOrientation", ScreenOrientation)
	Register_Reflected_Enum(registry, "ScrollBarInset", ScrollBarInset)
	Register_Reflected_Enum(registry, "ScrollingDirection", ScrollingDirection)
	Register_Reflected_Enum(registry, "SecurityCapability", SecurityCapability)
	Register_Reflected_Enum(registry, "SelectionBehavior", SelectionBehavior)
	Register_Reflected_Enum(registry, "SelectionRenderMode", SelectionRenderMode)
	Register_Reflected_Enum(registry, "SelfViewPosition", SelfViewPosition)
	Register_Reflected_Enum(registry, "SensorMode", SensorMode)
	Register_Reflected_Enum(registry, "SensorUpdateType", SensorUpdateType)
	Register_Reflected_Enum(registry, "ServerLiveEditingMode", ServerLiveEditingMode)
	Register_Reflected_Enum(registry, "ServiceVisibility", ServiceVisibility)
	Register_Reflected_Enum(registry, "Severity", Severity)
	Register_Reflected_Enum(registry, "ShowAdResult", ShowAdResult)
	Register_Reflected_Enum(registry, "SignalBehavior", SignalBehavior)
	Register_Reflected_Enum(registry, "SingleplayerScriptMode", SingleplayerScriptMode)
	Register_Reflected_Enum(registry, "SizeConstraint", SizeConstraint)
	Register_Reflected_Enum(registry, "SolverConvergenceMetricType", SolverConvergenceMetricType)
	Register_Reflected_Enum(
		registry,
		"SolverConvergenceVisualizationMode",
		SolverConvergenceVisualizationMode,
	)
	Register_Reflected_Enum(registry, "SortDirection", SortDirection)
	Register_Reflected_Enum(registry, "SortOrder", SortOrder)
	Register_Reflected_Enum(registry, "SpecialKey", SpecialKey)
	Register_Reflected_Enum(registry, "StartCorner", StartCorner)
	Register_Reflected_Enum(registry, "StateObjectFieldType", StateObjectFieldType)
	Register_Reflected_Enum(registry, "Status", Status)
	Register_Reflected_Enum(registry, "StepFrequency", StepFrequency)
	Register_Reflected_Enum(registry, "StreamOutBehavior", StreamOutBehavior)
	Register_Reflected_Enum(registry, "StreamingIntegrityMode", StreamingIntegrityMode)
	Register_Reflected_Enum(registry, "StreamingPauseMode", StreamingPauseMode)
	Register_Reflected_Enum(registry, "StrokeSizingMode", StrokeSizingMode)
	Register_Reflected_Enum(registry, "StudioCloseMode", StudioCloseMode)
	Register_Reflected_Enum(registry, "StudioDataModelType", StudioDataModelType)
	Register_Reflected_Enum(
		registry,
		"StudioPlaceUpdateFailureReason",
		StudioPlaceUpdateFailureReason,
	)
	Register_Reflected_Enum(
		registry,
		"StudioScriptEditorColorCategories",
		StudioScriptEditorColorCategories,
	)
	Register_Reflected_Enum(
		registry,
		"StudioScriptEditorColorPresets",
		StudioScriptEditorColorPresets,
	)
	Register_Reflected_Enum(registry, "StudioStyleGuideColor", StudioStyleGuideColor)
	Register_Reflected_Enum(registry, "StudioStyleGuideModifier", StudioStyleGuideModifier)
	Register_Reflected_Enum(registry, "Style", Style)
	Register_Reflected_Enum(registry, "SubscriptionExpirationReason", SubscriptionExpirationReason)
	Register_Reflected_Enum(registry, "SubscriptionPaymentStatus", SubscriptionPaymentStatus)
	Register_Reflected_Enum(registry, "SubscriptionPeriod", SubscriptionPeriod)
	Register_Reflected_Enum(registry, "SubscriptionState", SubscriptionState)
	Register_Reflected_Enum(registry, "SurfaceConstraint", SurfaceConstraint)
	Register_Reflected_Enum(registry, "SurfaceGuiShape", SurfaceGuiShape)
	Register_Reflected_Enum(registry, "SurfaceGuiSizingMode", SurfaceGuiSizingMode)
	Register_Reflected_Enum(registry, "SurfaceType", SurfaceType)
	Register_Reflected_Enum(registry, "SwipeDirection", SwipeDirection)
	Register_Reflected_Enum(registry, "SystemThemeValue", SystemThemeValue)
	Register_Reflected_Enum(registry, "TableMajorAxis", TableMajorAxis)
	Register_Reflected_Enum(registry, "TeamCreateErrorState", TeamCreateErrorState)
	Register_Reflected_Enum(registry, "Technology", Technology)
	Register_Reflected_Enum(registry, "TelemetryBackend", TelemetryBackend)
	Register_Reflected_Enum(registry, "TelemetryStandardizedField", TelemetryStandardizedField)
	Register_Reflected_Enum(registry, "TeleportMethod", TeleportMethod)
	Register_Reflected_Enum(registry, "TeleportResult", TeleportResult)
	Register_Reflected_Enum(registry, "TeleportState", TeleportState)
	Register_Reflected_Enum(registry, "TeleportType", TeleportType)
	Register_Reflected_Enum(registry, "TerrainAcquisitionMethod", TerrainAcquisitionMethod)
	Register_Reflected_Enum(registry, "TerrainFace", TerrainFace)
	Register_Reflected_Enum(registry, "TextChatMessageStatus", TextChatMessageStatus)
	Register_Reflected_Enum(registry, "TextDirection", TextDirection)
	Register_Reflected_Enum(registry, "TextFilterContext", TextFilterContext)
	Register_Reflected_Enum(registry, "TextInputType", TextInputType)
	Register_Reflected_Enum(registry, "TextTruncate", TextTruncate)
	Register_Reflected_Enum(registry, "TextXAlignment", TextXAlignment)
	Register_Reflected_Enum(registry, "TextYAlignment", TextYAlignment)
	Register_Reflected_Enum(registry, "TextureMode", TextureMode)
	Register_Reflected_Enum(registry, "TextureQueryType", TextureQueryType)
	Register_Reflected_Enum(registry, "ThreadPoolConfig", ThreadPoolConfig)
	Register_Reflected_Enum(registry, "ThrottlingPriority", ThrottlingPriority)
	Register_Reflected_Enum(registry, "ThumbnailSize", ThumbnailSize)
	Register_Reflected_Enum(registry, "ThumbnailType", ThumbnailType)
	Register_Reflected_Enum(registry, "TickCountSampleMethod", TickCountSampleMethod)
	Register_Reflected_Enum(registry, "TonemapperPreset", TonemapperPreset)
	Register_Reflected_Enum(registry, "TopBottom", TopBottom)
	Register_Reflected_Enum(registry, "TouchCameraMovementMode", TouchCameraMovementMode)
	Register_Reflected_Enum(registry, "Path3DMode", Path3DMode)
	Register_Reflected_Enum(registry, "KinemiumDownscaleMode", KinemiumDownscaleMode)
	Register_Reflected_Enum(registry, "PluginIntents", PluginIntents)
	Register_Reflected_Enum(registry, "KinemiumUpscaleMode", KinemiumUpscaleMode)
	Register_Reflected_Enum(registry, "KinemiumBloomMode", KinemiumBloomMode)
	Register_Reflected_Enum(registry, "KinemiumFogMode", KinemiumFogMode)
	Register_Reflected_Enum(registry, "WorkspaceMaterialMode", WorkspaceMaterialMode)
	Register_Reflected_Enum(registry, "KinemiumTonemapMode", KinemiumTonemapMode)
	Register_Reflected_Enum(registry, "KinemiumOutputMode", KinemiumOutputMode)
	Register_Reflected_Enum(registry, "ParticleTransparencyMode", ParticleTransparencyMode)
	Register_Reflected_Enum(registry, "ParticleBlendMode", ParticleBlendMode)
	Register_Reflected_Enum(registry, "ParticleCullMode", ParticleCullMode)
	Register_Reflected_Enum(registry, "ParticleBillboardMode", ParticleBillboardMode)
	Register_Reflected_Enum(registry, "UIParticleEmitterShape", UIParticleEmitterShape)
	Register_Reflected_Enum(registry, "KinemiumGraphicsPreset", KinemiumGraphicsPreset)
	Register_Reflected_Enum(registry, "KeyCode", KeyCode)
	Register_Reflected_Enum(registry, "GraphicsLevel", GraphicsLevel)
	Register_Reflected_Enum(registry, "MachineNetworkOwner", MachineNetworkOwner)
	Register_Reflected_Enum(registry, "NotificationAnchor", NotificationAnchor)
	Register_Reflected_Enum(registry, "NotificationState", NotificationState)
	Register_Reflected_Enum(registry, "GamepadAxis", GamepadAxis)
	Register_Reflected_Enum(registry, "UserInputType", UserInputType)
	Register_Reflected_Enum(registry, "VelocityConstraintMode", VelocityConstraintMode)
	Register_Reflected_Enum(registry, "Material", Material)
	Register_Reflected_Enum(registry, "UserInputState", UserInputState)
	Register_Reflected_Enum(registry, "MouseButton", MouseButton)
	Register_Reflected_Enum(registry, "KinemiumMouseCursor", KinemiumMouseCursor)
	Register_Reflected_Enum(registry, "VerticalAlignment", VerticalAlignment)
	Register_Reflected_Enum(registry, "UIFlexMode", UIFlexMode)
	Register_Reflected_Enum(registry, "EasingDirection", EasingDirection)
	Register_Reflected_Enum(registry, "Face", Face)
	Register_Reflected_Enum(registry, "GameContext", GameContext)
	Register_Reflected_Enum(registry, "ZIndexBehavior", ZIndexBehavior)
	Register_Reflected_Enum(registry, "ConstraintType", ConstraintType)
	Register_Reflected_Enum(registry, "CollisionGroup", CollisionGroup)
	Register_Reflected_Enum(registry, "BodyType2D", BodyType2D)
	Register_Reflected_Enum(registry, "ShapeType2D", ShapeType2D)
	Register_Reflected_Enum(registry, "PhysicsEngine", PhysicsEngine)
	Register_Reflected_Enum(registry, "JointType2D", JointType2D)
	Register_Reflected_Enum(registry, "RaycastMode2D", RaycastMode2D)
	Register_Reflected_Enum(registry, "CollisionDetection2D", CollisionDetection2D)
	Register_Reflected_Enum(registry, "ContactState2D", ContactState2D)
	Register_Reflected_Enum(registry, "BodySleepState2D", BodySleepState2D)
	Register_Reflected_Enum(registry, "RigidbodyConstraints2D", RigidbodyConstraints2D)
	Register_Reflected_Enum(registry, "ForceMode2D", ForceMode2D)
	Register_Reflected_Enum(registry, "PhysicsMaterialCombine", PhysicsMaterialCombine)
	Register_Reflected_Enum(registry, "AudioBackend", AudioBackend)
	Register_Reflected_Enum(registry, "CameraType", CameraType)
	Register_Reflected_Enum(registry, "ReplicationMode", ReplicationMode)
	Register_Reflected_Enum(registry, "NetworkReliability", NetworkReliability)
	Register_Reflected_Enum(registry, "TouchMovementMode", TouchMovementMode)
	Register_Reflected_Enum(registry, "TrackerError", TrackerError)
	Register_Reflected_Enum(registry, "TrackerExtrapolationFlagMode", TrackerExtrapolationFlagMode)
	Register_Reflected_Enum(registry, "TrackerFaceTrackingStatus", TrackerFaceTrackingStatus)
	Register_Reflected_Enum(registry, "TrackerLodFlagMode", TrackerLodFlagMode)
	Register_Reflected_Enum(registry, "TrackerLodValueMode", TrackerLodValueMode)
	Register_Reflected_Enum(registry, "TrackerMode", TrackerMode)
	Register_Reflected_Enum(registry, "TrackerPromptEvent", TrackerPromptEvent)
	Register_Reflected_Enum(registry, "TrackerType", TrackerType)
	Register_Reflected_Enum(registry, "TriStateBoolean", TriStateBoolean)
	Register_Reflected_Enum(registry, "TweenStatus", TweenStatus)
	Register_Reflected_Enum(registry, "UICaptureMode", UICaptureMode)
	Register_Reflected_Enum(
		registry,
		"UIDragDetectorBoundingBehavior",
		UIDragDetectorBoundingBehavior,
	)
	Register_Reflected_Enum(registry, "UIDragDetectorDragRelativity", UIDragDetectorDragRelativity)
	Register_Reflected_Enum(registry, "UIDragDetectorDragSpace", UIDragDetectorDragSpace)
	Register_Reflected_Enum(registry, "UIDragDetectorDragStyle", UIDragDetectorDragStyle)
	Register_Reflected_Enum(registry, "UIDragDetectorResponseStyle", UIDragDetectorResponseStyle)
	Register_Reflected_Enum(registry, "UIDragSpeedAxisMapping", UIDragSpeedAxisMapping)
	Register_Reflected_Enum(registry, "UIFlexAlignment", UIFlexAlignment)
	Register_Reflected_Enum(registry, "UITheme", UITheme)
	Register_Reflected_Enum(registry, "UiMessageType", UiMessageType)
	Register_Reflected_Enum(registry, "UpdateState", UpdateState)
	Register_Reflected_Enum(registry, "UploadCaptureResult", UploadCaptureResult)
	Register_Reflected_Enum(registry, "UsageContext", UsageContext)
	Register_Reflected_Enum(registry, "UserCFrame", UserCFrame)
	Register_Reflected_Enum(registry, "VRComfortSetting", VRComfortSetting)
	Register_Reflected_Enum(registry, "VRControllerModelMode", VRControllerModelMode)
	Register_Reflected_Enum(registry, "VRDeviceType", VRDeviceType)
	Register_Reflected_Enum(registry, "VRLaserPointerMode", VRLaserPointerMode)
	Register_Reflected_Enum(registry, "VRSafetyBubbleMode", VRSafetyBubbleMode)
	Register_Reflected_Enum(registry, "VRScaling", VRScaling)
	Register_Reflected_Enum(registry, "VRSessionState", VRSessionState)
	Register_Reflected_Enum(registry, "VRTouchpad", VRTouchpad)
	Register_Reflected_Enum(registry, "VRTouchpadMode", VRTouchpadMode)
	Register_Reflected_Enum(registry, "VerticalScrollBarPosition", VerticalScrollBarPosition)
	Register_Reflected_Enum(registry, "VibrationMotor", VibrationMotor)
	Register_Reflected_Enum(registry, "VideoCaptureResult", VideoCaptureResult)
	Register_Reflected_Enum(registry, "VideoCaptureStartedResult", VideoCaptureStartedResult)
	Register_Reflected_Enum(registry, "VideoDeviceCaptureQuality", VideoDeviceCaptureQuality)
	Register_Reflected_Enum(registry, "VideoError", VideoError)
	Register_Reflected_Enum(registry, "VideoSampleSize", VideoSampleSize)
	Register_Reflected_Enum(registry, "ViewMode", ViewMode)
	Register_Reflected_Enum(registry, "VirtualCursorMode", VirtualCursorMode)
	Register_Reflected_Enum(registry, "VirtualInputMode", VirtualInputMode)
	Register_Reflected_Enum(
		registry,
		"VoiceChatDistanceAttenuationType",
		VoiceChatDistanceAttenuationType,
	)
	Register_Reflected_Enum(registry, "VoiceChatState", VoiceChatState)
	Register_Reflected_Enum(registry, "VoiceClientLeaveReasons", VoiceClientLeaveReasons)
	Register_Reflected_Enum(registry, "VoiceControlPath", VoiceControlPath)
	Register_Reflected_Enum(registry, "VolumetricAudio", VolumetricAudio)
	Register_Reflected_Enum(registry, "WaterDirection", WaterDirection)
	Register_Reflected_Enum(registry, "WaterForce", WaterForce)
	Register_Reflected_Enum(registry, "WebSocketState", WebSocketState)
	Register_Reflected_Enum(registry, "WebStreamClientState", WebStreamClientState)
	Register_Reflected_Enum(registry, "WebStreamClientType", WebStreamClientType)
	Register_Reflected_Enum(registry, "WeldConstraintPreserve", WeldConstraintPreserve)
	Register_Reflected_Enum(registry, "WhisperChatPrivacyMode", WhisperChatPrivacyMode)
	Register_Reflected_Enum(registry, "WrapLayerAutoSkin", WrapLayerAutoSkin)
	Register_Reflected_Enum(registry, "WrapLayerDebugMode", WrapLayerDebugMode)
	Register_Reflected_Enum(registry, "WrapTargetDebugMode", WrapTargetDebugMode)
	Register_Reflected_Enum(registry, "InputSink", InputSink)
	Register_Reflected_Enum(registry, "ProjectionType", ProjectionType)
	Register_Reflected_Enum(registry, "OrthographicMode", OrthographicMode)
	Register_Reflected_Enum(registry, "GradientTileMode", GradientTileMode)
	Register_Reflected_Enum(registry, "GradientType", GradientType)
	Register_Reflected_Enum(registry, "LightAttenuationMode", LightAttenuationMode)
	Register_Reflected_Enum(registry, "GameAvatarType", GameAvatarType)
	Register_Reflected_Enum(registry, "PredictiveStreamingMode", PredictiveStreamingMode)
}
