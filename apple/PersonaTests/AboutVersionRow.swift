import SwiftUI

/// An immutable, application-owned snapshot. The native adapter resolves a missing version to the localized
/// "Not provided" resource before creating this model; the view receives only a resolved display value.
protocol AboutVersionModel: RefractModel {
    var versionName: String { get }
}

/// The test fixture draws the version row from the supplied snapshot.
struct AboutVersionRow: View {
    let model: AboutVersionModel

    var body: some View {
        SettingsReadOnlyRow(title: "settings.about.version", value: model.versionName)
    }
}
