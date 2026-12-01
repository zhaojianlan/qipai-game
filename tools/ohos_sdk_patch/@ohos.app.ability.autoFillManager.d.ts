/*
 * Copyright (c) 2023-2024 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
/**
 * @file
 * @kit AbilityKit
 *
 * LOCAL PATCH (see tools/patch_ohos_sdk_autofill.py).
 *
 * HarmonyOS 6.x / OpenHarmony API 24 gutted the autoFill API: only
 * `requestAutoSave(context, callback)` and `AutoSaveCallback` survived.
 * The OpenHarmony-SIG Flutter fork (oh-3.50.0-preview) ships an engine HAR
 * that was compiled against API 17/18, where the full autoFill surface
 * existed. ArkTS type-checks the whole HAR regardless of runtime guards, so
 * the build fails with 15 errors in OhosAutoFillHelper.ets.
 *
 * This file restores the pre-API-24 declarations so the engine HAR compiles.
 * It is a TYPE-ONLY shim: at runtime the engine never calls these APIs
 * because it guards every call site with
 *     if (deviceInfo.sdkApiVersion < AUTOFILL_SUPPORT_API /* == 26 *\/)
 * so on API 24 devices the autofill path is dead code (this app has no
 * text input either).
 */
import type { UIContext } from './@ohos.arkui.UIContext';

/**
 * This module provides the function of auto fill manager.
 *
 * @namespace autoFillManager
 * @syscap SystemCapability.Ability.AbilityRuntime.AbilityCore
 * @stagemodelonly
 */
declare namespace autoFillManager {
    /**
     * Auto save callback.
     *
     * @interface AutoSaveCallback
     * @syscap SystemCapability.Ability.AbilityRuntime.AbilityCore
     * @stagemodelonly
     */
    export interface AutoSaveCallback {
        /**
         * Called when auto save request is successfully handled.
         */
        onSuccess(): void;
        /**
         * Called when auto save request is failed to be handled.
         */
        onFailure(): void;
    }

    /**
     * Type of the field that can be auto filled.
     * Only the four values below are supported by current devices.
     */
    export enum AutoFillType {
        UNSPECIFIED = 0,
        PASSWORD = 1,
        USER_NAME = 2,
        NEW_PASSWORD = 3,
    }

    /**
     * What triggered an auto fill request.
     */
    export enum AutoFillTriggerType {
        AUTO_REQUEST = 0,
        MANUAL_REQUEST = 1,
    }

    /**
     * Screen-space rectangle, mirrors OHOS AbilityBase::Rect.
     */
    export interface AutoFillManagerRect {
        left: number;
        top: number;
        width: number;
        height: number;
    }

    /**
     * One auto-fillable field inside the current view.
     */
    export interface AutoFillManagerPageNodeInfo {
        id: number;
        depth: number;
        autoFillType: AutoFillType;
        tag: string;
        value: string;
        placeholder: string;
        enableAutoFill: boolean;
        rect: AutoFillManagerRect;
        isFocus: boolean;
    }

    /**
     * Snapshot of the current view handed to the auto fill manager.
     */
    export interface ViewData {
        bundleName: string;
        moduleName: string;
        abilityName: string;
        pageUrl: string;
        pageNodeInfos: AutoFillManagerPageNodeInfo[];
        pageRect: AutoFillManagerRect;
        isUserSelected: boolean;
        isOtherAccount: boolean;
    }

    /**
     * Free-form extra payload carried by a fill request.
     */
    export interface AutoFillCustomData {
        data: Record<string, string>;
    }

    /**
     * Auto fill request.
     */
    export interface FillRequest {
        type: AutoFillType;
        viewData: ViewData;
        customData: AutoFillCustomData;
        isPopup: boolean;
        triggerType: AutoFillTriggerType;
    }

    /**
     * Auto save request.
     */
    export interface SaveRequest {
        viewData: ViewData;
    }

    /**
     * Failure reported by the auto fill manager.
     */
    export interface FillFailureResult {
        errCode: number;
    }

    /**
     * Callbacks for an auto fill request.
     */
    export interface AutoFillCallback {
        onSuccess(data: ViewData): void;
        onFailure(result: FillFailureResult): void;
    }

    /**
     * Trigger an auto fill request.
     *
     * @param { UIContext } context - the ui context the request runs in.
     * @param { FillRequest } request - the fields to be filled.
     * @param { AutoFillCallback } callback - receives the fill result.
     */
    export function requestAutoFill(context: UIContext, request: FillRequest,
        callback: AutoFillCallback): void;

    /**
     * Trigger an auto save request.
     *
     * @param { UIContext } context - the ui context the request runs in.
     * @param { SaveRequest } request - the view to be saved.
     * @param { AutoSaveCallback } callback - receives the save result.
     */
    export function requestAutoSave(context: UIContext, request: SaveRequest,
        callback: AutoSaveCallback): void;
}
export default autoFillManager;
