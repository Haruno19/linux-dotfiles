import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_city: city.text

    Kirigami.FormLayout {
        QQC2.TextField {
            id: city
            Kirigami.FormData.label: "City:"
            placeholderText: "Naples, Italy"
        }
        QQC2.Label {
            text: "A city name, optionally followed by a comma and the country or region."
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
    }
}
