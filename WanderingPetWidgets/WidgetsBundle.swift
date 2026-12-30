import WidgetKit
import SwiftUI

@main
struct WanderingPetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        PetWidget()
        PetLiveActivityWidget()
    }
}
