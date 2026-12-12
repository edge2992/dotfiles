// mutter 46 は画面全体を覆う Wayland ウィンドウにスキャンアウト用の dmabuf feedback を送る。
// NVIDIA が primary で AMD iGPU も画面を持つこの構成では、クライアントがそれに従って
// LINEAR バッファへ切り替え、合成に戻ると mutter が NVIDIA 側でそれをテクスチャにできない。
// 結果、OpenGL のクライアントは描画が止まり、Vulkan のクライアントは protocol error で落ちる。
// 直接スキャンアウトを止めれば feedback 自体が出ない。上流の修正は mutter 50 系
// (https://gitlab.gnome.org/GNOME/mutter/-/work_items/5012)。API も変わるため 46 専用。
import Meta from 'gi://Meta';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class DisableUnredirectExtension extends Extension {
    enable() {
        Meta.disable_unredirect_for_display(global.display);
    }

    disable() {
        Meta.enable_unredirect_for_display(global.display);
    }
}
