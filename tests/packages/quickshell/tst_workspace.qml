import QtTest
import "../../../packages/quickshell/Services/Workspace.js" as Workspace

TestCase {
    name: "Workspace"

    function test_numbers() {
        compare(Workspace.label({name: "w0"}), "1");
        compare(Workspace.label({name: "w9"}), "0");
        compare(Workspace.label({name: null, idx: 4}), "4");
    }

    function test_layout() {
        const tiles = Workspace.arrange([
            {layout: {tile_pos_in_workspace_view: [-100, 0], tile_size: [100, 200]}},
            {layout: {tile_pos_in_workspace_view: [0, 100], tile_size: [300, 100]}}
        ]);
        compare(tiles[0].x, 0);
        compare(tiles[0].width, 0.25);
        compare(tiles[1].x, 0.25);
        compare(tiles[1].y, 0.5);
        compare(tiles[1].height, 0.5);
    }

    function test_fallback() {
        compare(Workspace.arrange([]).length, 0);
        const tiles = Workspace.arrange([{}, {layout: {tile_pos_in_workspace_view: null}}]);
        compare(tiles[1].x, 0.5);
        compare(tiles[1].width, 0.5);
    }
}
