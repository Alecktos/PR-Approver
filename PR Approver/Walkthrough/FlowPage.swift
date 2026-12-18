import PRApproverCore
import SwiftUI

/// The start of a flow: its story, and the steps it takes through the code.
struct FlowPage: View {
    let flow: PRWalkthrough.Flow
    let number: Int
    let count: Int
    let open: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Flow \(number) of \(count)", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
            FindableText(flow.title)
                .font(.largeTitle.bold())
            FindableText(markdown(flow.story))
                .font(.title3)
                .lineSpacing(3)
            VStack(alignment: .leading, spacing: 10) {
                Text("How It Runs")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(flow.steps.indices, id: \.self) { index in
                        StepRow(step: flow.steps[index], number: index + 1) { open(index) }
                        if index < flow.steps.count - 1 {
                            Divider()
                        }
                    }
                }
                .background(.background.secondary, in: .rect(cornerRadius: 10))
            }
        }
        .textSelection(.enabled)
    }
}

private struct StepRow: View {
    let step: PRWalkthrough.Step
    let number: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Text("\(number)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(step.role.tint))
                VStack(alignment: .leading, spacing: 2) {
                    FindableText(step.title).font(.headline)
                    HStack(spacing: 8) {
                        RoleLabel(role: step.role)
                        FindableText(step.path.fileName)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
