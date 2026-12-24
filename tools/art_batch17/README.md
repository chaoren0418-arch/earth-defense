# art_batch17 — 規格外候選 24 張（試玩發現、使用者批准）

分支 `art/skeleton-v1`，路徑 `tools/art_batch17/`。每個 `.b64` 以 base64 解碼即原檔，
以 `manifest.json` 的 sha256/bytes 驗證。預覽 preview_A_skilltree / preview_B_items /
preview_C_skins 以 WebP q85 交付（原 PNG 過大）。

## 清單（A 10 + B 5 + C 9 = 24）
- A 技能樹 10：skilltree_bg（夜色村莊神木，中央樹幹留乾淨深色區給節點連線）、
  skill_node_center/lit/ready/locked（木牌年輪紅繩/紙燈籠/銅鈴/藤蔓木鎖）、
  elem_fire/water/thunder/wind/earth（陶火盆/竹筒倒水/雷公鼓/風車/陶罐發芽）
- B 物件 5：home_mail（飛鴿竹筒紅繩，右上徽章角留空）、item_gear_box/_epic
  （原木鐵箍箱/深紅金箍玉扣箱）、icon_gold（方孔銅錢串疊金元寶）、
  proj_arrow（木桿石鏃羽毛尾羽）
- C 西洋皮膚 9：skin_musketeer/archer/cadet/centurion/pirate/viking/spartan/
  valkyrie/highlander（512x512、腳底 y=490、邊距 >=16px；盾面太陽紋/木紋無十字、
  海盜無槍無骷髏徽、musketeer 酒紅墨綠細劍無火槍）

檔名/尺寸依 repo assets/art 實際存在者；第十六批已交的 skin_knight/general/
cossack/ninja、item_gear 等未重做。錨點並排對照與禁止清單檢查已做（粗黑描邊、
飽和厚實、村莊低科技；無扁平幾何/槍砲科技外太空/愛心星星腮紅/文字十字）。

## 已知小出入
- home_mail 竹筒掛胸前非喙銜；proj_arrow 水平微拉寬 1.25 倍保可讀。
- skill_node_ready 銅鈴偏大、locked 鎖梁偏灰石感、elem_wind 氣流淺底較淡。
- skin_valkyrie 藍披風面積較多（近騎士錨點，非藍白科技）；
  centurion/spartan/highlander 腳底略高於 490（披風/劍尖為最低點）；
  musketeer/archer/cadet 身形略窄於同組其他皮膚。
