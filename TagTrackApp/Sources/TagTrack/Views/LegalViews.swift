import SwiftUI

struct PrivacyPolicyView: View {
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Privacy Policy".localized())
                    .font(.title).bold()
                
                Text("Last Updated: June 18, 2026".localized())
                    .font(.caption).foregroundColor(.secondary)
                
                if let url = URL(string: "https://privacy.algorixstudio.com") {
                    Link(destination: url) {
                        Label("View Online".localized(), systemImage: "safari")
                            .font(.subheadline)
                    }
                    .padding(.bottom, 10)
                }

                Group {
                    Text("1. Data Collection".localized())
                        .font(.headline)
                    Text("Privacy_DataCollection_Detail".localized())
                    
                    Text("2. Advertisements".localized())
                        .font(.headline)
                    Text("Privacy_Ads_Detail".localized())
                    
                    Text("3. Contact Us".localized())
                        .font(.headline)
                    Text("Privacy_Contact_Detail".localized())
                }
                
                Spacer()
            }
            .padding()
        }
        .navigationTitle("Privacy Policy".localized())
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TermsOfServiceView: View {
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Terms of Service".localized())
                    .font(.title).bold()
                
                Text("Last Updated: June 18, 2026".localized())
                    .font(.caption).foregroundColor(.secondary)
                
                Group {
                    Text("1. Service Usage".localized())
                        .font(.headline)
                    Text("Terms_Usage_Detail".localized())
                    
                    Text("2. Subscriptions".localized())
                        .font(.headline)
                    Text("Terms_Subs_Detail".localized())
                    
                    Text("3. Disclaimer".localized())
                        .font(.headline)
                    Text("Terms_Disclaimer_Detail".localized())
                }
                
                Spacer()
            }
            .padding()
        }
        .navigationTitle("Terms of Service".localized())
        .navigationBarTitleDisplayMode(.inline)
    }
}
