import QtQuick
import QtTest
import "../qml" as App

// The number field's keys work and stay readable, and the drive meter tells the truth.
Item {
    width: 400
    height: 200

    App.GlassSpinBox { id: spin; from: 0; to: 3; editable: true }
    App.DriveSpaceMeter { id: meter; y: 80; width: 140; height: 16 }

    TestCase {
        name: "GlassSpinBox"
        when: windowShown

        function test_keysChangeTheValue() {
            spin.value = 0
            const plus = findChild(spin, "spinIncrease"), minus = findChild(spin, "spinDecrease")
            mouseClick(plus)
            mouseClick(plus)
            compare(spin.value, 2)
            mouseClick(minus)
            compare(spin.value, 1)
            spin.value = 3
            verify(!plus.usable && minus.usable)
        }

        function test_signsAreReadableInEveryTheme() {
            const before = App.MaterialTheme.current
            for (const id of Object.keys(App.MaterialTheme.builtins).concat(["mdm-classic"])) {
                App.MaterialTheme.current = id
                for (const value of [1, 3]) {
                    spin.value = value
                    for (const name of ["spinIncrease", "spinDecrease"]) {
                        const key = findChild(spin, name)
                        if (key.usable)
                            verify(App.MaterialTheme.contrastRatio(key.ink, key.face) >= 4.5, id + " " + name)
                    }
                }
            }
            App.MaterialTheme.current = before
        }

        function test_meterCells_data() {
            return [
                {tag: "half full", available: 500, incoming: 100, used: .5, arriving: .1},
                {tag: "tiny download", available: 500, incoming: 1, used: .5, arriving: -1},
                {tag: "nearly full", available: 1, incoming: 1, used: -1, arriving: -1},
                {tag: "too large", available: 200, incoming: 900, used: .8, arriving: .2}]
        }
        function test_meterCells(row) {
            meter.capacity = 1000
            meter.available = row.available
            meter.incoming = row.incoming
            if (row.used >= 0)
                fuzzyCompare(meter.usedCells / meter.cells, row.used, .001)
            if (row.arriving >= 0)
                fuzzyCompare(meter.arrivingCells / meter.cells, row.arriving, .001)
            else
                verify(meter.arrivingCells >= .34)
            verify(meter.usedCells + meter.arrivingCells <= meter.cells + .001)
            compare(meter.fits, row.incoming <= row.available)
        }
    }
}
