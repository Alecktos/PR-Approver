import PRApproverCore
import SwiftUI

struct RoleBadge: View {
    let role: PRWalkthrough.Role

    var body: some View {
        RoleLabel(role: role)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(role.tint.opacity(0.15), in: .capsule)
    }
}

struct RoleLabel: View {
    let role: PRWalkthrough.Role

    var body: some View {
        Label(role.title, systemImage: role.symbol)
            .foregroundStyle(role.tint)
    }
}

extension PRWalkthrough.Role {
    var title: String {
        switch self {
        case .entryPoint: String(localized: "Entry point")
        case .coreLogic: String(localized: "Core logic")
        case .data: String(localized: "Data")
        case .userInterface: String(localized: "User interface")
        case .integration: String(localized: "Integration")
        case .tests: String(localized: "Tests")
        case .configuration: String(localized: "Configuration")
        }
    }

    var symbol: String {
        switch self {
        case .entryPoint: "arrow.right.circle.fill"
        case .coreLogic: "gearshape.2.fill"
        case .data: "cylinder.split.1x2.fill"
        case .userInterface: "macwindow"
        case .integration: "point.3.connected.trianglepath.dotted"
        case .tests: "checkmark.diamond.fill"
        case .configuration: "slider.horizontal.3"
        }
    }

    var tint: Color {
        switch self {
        case .entryPoint: .blue
        case .coreLogic: .indigo
        case .data: .teal
        case .userInterface: .purple
        case .integration: .orange
        case .tests: .pink
        case .configuration: .gray
        }
    }
}
