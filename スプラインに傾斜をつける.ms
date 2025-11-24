/* ================================================================================
スクリプト名: Spline Slope Manager (スプライン勾配作成ツール)

概要:
  建築・土木設計向けに、スプラインに対して正確な勾配（スロープ）を作成するツールです。
  3ds Max標準の機能とは異なり、「水平距離（XY平面上の長さ）」を基準に計算するため、
  何度適用してもスプラインが伸びたり形状が破綻することがありません。

主な機能:
  1. 勾配(%) または 高さ(m) 指定によるスロープ作成
  2. ベジェ曲線のハンドル形状を維持したままの正確なZ移動
  3. 「始点の高さ」を基準に再計算するため、値を変更して何度でもやり直しが可能
  4. 現在の水平全長・高低差・平均勾配の自動計測と表示
  5. スプラインを始点の高さに揃える「平坦化」機能

動作環境: 3ds Max 2019 以降

使い方:
  1. このスクリプトを 3ds Max のスクリプトエディタで開き、Ctrl+E で実行します。
  2. UIが表示されたら、対象のライン（スプライン）を選択します。
  3. [情報を更新 / 取得] ボタンで現在の状態を確認できます。
  4. 勾配(%) または 高さ(m) を入力し、[勾配を適用 (OK)] を押します。
  
更新履歴:
  - Ver 1.0: 初版作成
  - Ver 1.1: 距離ベース計算の実装
  - Ver 1.2: 水平距離(XY)計算による形状安定化、平坦化ツールの追加
================================================================================ */

try(destroyDialog roll_SplineSlopeTools)catch()

-- ==============================================
-- 関数定義エリア
-- ==============================================

-- [関数] ベジェ曲線の特定t(0.0-1.0)における座標を計算
fn getBezierPos p0 p1 p2 p3 t =
(
    local u = 1.0 - t
    local tt = t * t
    local uu = u * u
    local uuu = uu * u
    local ttt = tt * t
    return (uuu * p0) + (3 * uu * t * p1) + (3 * u * tt * p2) + (ttt * p3)
)

-- [関数] セグメントの「水平距離(XY平面)」を近似計算
-- Z軸を無視することで、傾斜適用後も距離が変わらないようにする
fn getSegmentCurveLengthFlat shapeObj splIndex segIndex =
(
    local k1 = getKnotPoint shapeObj splIndex segIndex
    local k2 = getKnotPoint shapeObj splIndex (segIndex + 1)
    local h1 = getOutVec shapeObj splIndex segIndex
    local h2 = getInVec shapeObj splIndex (segIndex + 1)
    
    local segLen = 0.0
    local prevPos = k1
    local steps = 10 -- 分割精度
    
    for i = 1 to steps do
    (
        local t = (i as float) / steps
        local currentPos = getBezierPos k1 h1 h2 k2 t
        
        -- Zを0にして水平距離だけを測る
        local pA = [prevPos.x, prevPos.y, 0]
        local pB = [currentPos.x, currentPos.y, 0]
        
        segLen += distance pA pB
        prevPos = currentPos
    )
    return segLen
)

-- [関数] スプライン全体の水平距離を計算
fn getSplineTotalLengthFlat sel = 
(
    local totalLength = 0.0
    local numS = numSplines sel
    if numS > 0 do
    (
        local s = 1 
        local numK = numKnots sel s
        if numK > 1 do
        (
            for i = 1 to (numK - 1) do
            (
                totalLength += getSegmentCurveLengthFlat sel s i
            )
        )
    )
    return totalLength
)

-- ==============================================
-- UI定義エリア
-- ==============================================

rollout roll_SplineSlopeTools "スプライン勾配ツール" width:240
(
    -- 現在の情報表示グループ
    group "現在の情報 (スプライン1)"
    (
        label lbl_len "水平全長: -- m" align:#left
        label lbl_diff "高低差: -- m" align:#left
        label lbl_currSlope "現在の平均勾配: -- %" align:#left
        button btn_getInfo "情報を更新 / 取得" width:200 height:25
    )
    
    -- 設定入力グループ
    group "設定"
    (
        radiobuttons rdo_mode "" labels:#("高さで指定 (m)", "勾配で指定 (%)") default:2 columns:1 align:#left
        spinner spn_height "終点の高さ (m): " range:[-100000, 100000, 1.5] type:#float fieldwidth:60 scale:0.1 enabled:false
        spinner spn_percent "勾配 (%): " range:[-100000, 100000, 5.0] type:#float fieldwidth:60 scale:0.1 enabled:true
    )

    -- アクションボタン
    button btn_apply "勾配を適用 (OK)" width:220 height:35 offset:[0,5]
    button btn_flatten "平坦に戻す (始点に揃える)" width:220 height:30 offset:[0,10]
    
    -- [処理] 情報を取得・表示
    fn updateInfo =
    (
        local sel = selection[1]
        if sel != undefined and (classOf sel == Line or classOf sel == SplineShape) then
        (
            local len = getSplineTotalLengthFlat sel
            local numK = numKnots sel 1
            
            -- 始点と終点のZ値を取得
            local z_start = (getKnotPoint sel 1 1).z
            local z_end = (getKnotPoint sel 1 numK).z
            local diff = z_end - z_start
            
            -- 表示更新
            lbl_len.text = "水平全長: " + (formattedPrint len format:".3f") + " (sys unit)"
            lbl_diff.text = "高低差: " + (formattedPrint diff format:".3f") + " (sys unit)"
            
            if len > 0.001 then (
                local slope = (diff / len) * 100.0
                lbl_currSlope.text = "現在の平均勾配: " + (formattedPrint slope format:".2f") + " %"
            ) else (
                lbl_currSlope.text = "現在の平均勾配: -- %"
            )
        )
        else
        (
            lbl_len.text = "水平全長: --"
            lbl_diff.text = "高低差: --"
            lbl_currSlope.text = "現在の平均勾配: --"
        )
    )

    -- UIイベント処理
    on rdo_mode changed state do
    (
        spn_height.enabled = (state == 1)
        spn_percent.enabled = (state == 2)
    )
    
    on btn_getInfo pressed do updateInfo()
    on roll_SplineSlopeTools open do updateInfo()

    -- [処理] 勾配適用メイン処理
    on btn_apply pressed do
    (
        local sel = selection[1]
        if sel == undefined or (classOf sel != Line and classOf sel != SplineShape) do (
            messageBox "ラインを選択してください。" title:"エラー"
            return false
        )

        undo "Spline Slope Apply" on
        (
            local numS = numSplines sel
            for s = 1 to numS do
            (
                local numK = numKnots sel s
                if numK > 1 then
                (
                    -- 基準となる始点高さを取得
                    local firstKnotPos = getKnotPoint sel s 1
                    local baseZ = firstKnotPos.z
                    
                    -- 水平距離でのセグメント長を事前計算
                    local segLengths = #()
                    local totalLength = 0.0
                    
                    for i = 1 to (numK - 1) do
                    (
                        local segLen = getSegmentCurveLengthFlat sel s i
                        append segLengths segLen
                        totalLength += segLen
                    )
                    
                    if totalLength > 0.0001 do
                    (
                        -- 目標高さ(Rise)の計算
                        local totalRise = 0.0
                        if rdo_mode.state == 1 then
                            totalRise = units.decodeValue ((spn_height.value as string) + "m")
                        else
                            totalRise = totalLength * (spn_percent.value / 100.0)

                        -- 各頂点への適用
                        local currentDist = 0.0
                        for k = 1 to numK do
                        (
                            if k > 1 do currentDist += segLengths[k-1]
                            
                            local ratio = currentDist / totalLength
                            local targetZ = baseZ + (totalRise * ratio)
                            
                            -- 頂点・ハンドル情報の取得
                            local k_pos = getKnotPoint sel s k
                            local in_vec = getInVec sel s k
                            local out_vec = getOutVec sel s k
                            
                            -- 差分計算 (現在の高さに関わらずターゲット高さへ補正)
                            local deltaZ = targetZ - k_pos.z
                            
                            -- 適用
                            k_pos.z += deltaZ
                            in_vec.z += deltaZ
                            out_vec.z += deltaZ
                            
                            setKnotPoint sel s k k_pos
                            setInVec sel s k in_vec
                            setOutVec sel s k out_vec
                        )
                    )
                )
            )
            updateShape sel
            updateInfo() -- 適用後に情報を再取得
        )
    )
    
    -- [処理] 平坦化処理
    on btn_flatten pressed do
    (
        local sel = selection[1]
        if sel == undefined or (classOf sel != Line and classOf sel != SplineShape) do return false
        
        undo "Flatten Spline" on
        (
            local numS = numSplines sel
            for s = 1 to numS do
            (
                local numK = numKnots sel s
                if numK > 0 do
                (
                    -- 始点の高さを取得して全点に適用
                    local baseZ = (getKnotPoint sel s 1).z
                    for k = 1 to numK do
                    (
                        local k_pos = getKnotPoint sel s k
                        local in_vec = getInVec sel s k
                        local out_vec = getOutVec sel s k
                        
                        k_pos.z = baseZ
                        in_vec.z = baseZ
                        out_vec.z = baseZ
                        
                        setKnotPoint sel s k k_pos
                        setInVec sel s k in_vec
                        setOutVec sel s k out_vec
                    )
                )
            )
            updateShape sel
            updateInfo()
        )
    )
)

createDialog roll_SplineSlopeTools