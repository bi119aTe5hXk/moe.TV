//
//  BangumiListView.swift
//  moe.TV
//
//  Created by bi119aTe5hXk on 2023/06/10.
//

import SwiftUI

struct BangumiListView: View {
	@StateObject var listVC = BangumiListViewController()
	@StateObject var detailVC = BangumiDetailViewController()
    @Binding var selectedItem: BangumiItemModel?
    @Binding var selectedFunc: FuncViewModel?
	@ObservedObject var loginVC: LoginViewController

	@State private var oldValue: FuncViewModel?

    var body: some View {
        if listVC.isLoading{
            ProgressView()
        }
		List(selection: $selectedItem) {
			ForEach(listVC.displayedBangumi(for: selectedFunc), id: \.self) { item in
                NavigationLink(value: item) {
                    BangumiCellView(bangumiItem: item)
                }
				.onAppear {
					listVC.loadNextPageIfNeeded(currentItem: item)
				}
			}
			if selectedFunc == .search, let offset = listVC.nextSearchPageOffset {
				ProgressView()
					.frame(maxWidth: .infinity)
					.id(offset)
					.onAppear {
						listVC.loadNextSearchPage(offset: offset)
					}
			} else if listVC.isLoadingNextPage {
				HStack {
					Spacer()
					ProgressView()
					Spacer()
				}
            }
		}
            .refreshable {
                print("refreshable.getBGMList")
                getBGMList(searchKeyword: listVC.submittedSearchKeyword)
            }
            .onChange(of: selectedFunc, initial: true) {  newValue in
				if oldValue != newValue {
					print("onChange.selectedFunc.getBGMList \(String(describing: newValue))")
					oldValue = newValue
					listVC.searchText = ""
					getBGMList()
				}
            }
			.onChange(of: detailVC.isFinished, initial: true) { newValue in
				if !newValue {
					print("onChange: finished loading")
					if let _ = detailVC.selectedID {
						print("onChange.detailVC.isLoading.getBGMList")
						getBGMList(searchKeyword: listVC.submittedSearchKeyword)
					}
				}
			}

            .modifier(OptionalSearchableViewModifier(
                isSearchable: listVC.isSearchable(selectedFunc: selectedFunc),
                selectedFunc: selectedFunc,
                listVC: listVC,
                searchString: $listVC.searchText))

        
            .alert("Albireo cookies may expired. Logout?",isPresented: $listVC.showLogoutAlert) {
                Button("Logout", role: .destructive) {
                    loginVC.logout()
                }
                Button("Stay login", role: .cancel) {
                    listVC.showLogoutAlert.toggle()
                }
                
            }
           
    }
    
    func getBGMList(searchKeyword: String = ""){
        listVC.getBGMList(funcType: selectedFunc, searchKeyword: searchKeyword)
        
    }
}



struct OptionalSearchableViewModifier: ViewModifier{
    let isSearchable: Bool
    let selectedFunc: FuncViewModel?
	let listVC: BangumiListViewController
    @Binding var searchString: String

	private let settingsHandler = SettingsHandler()

	@State private var showDeleteKeywordAlert: Bool = false


    func body(content: Content) -> some View {
		var searchHistory = settingsHandler.getSearchHistory()

        switch isSearchable{
        case true:
            if selectedFunc == .search{
				//for search via API
                content
                    .searchable(text: $searchString, prompt: "Search on Cloud")
					.searchSuggestions {
						if searchString.isEmpty && searchHistory.count > 0{

#if !os(tvOS)
							Section("History") {
								ForEach(searchHistory, id: \.self) { history in
									Label(history, systemImage: "clock.arrow.circlepath")
										.searchCompletion(history)
										.swipeActions(edge: .trailing, allowsFullSwipe: true) {
											Button(role: .destructive) {
												searchHistory.removeAll { $0 == history }
												settingsHandler.setSearchHistory(history: searchHistory)
											} label: {
												Text("Delete")
											}
										}

								}
							}
#else
							ForEach(searchHistory, id: \.self) { history in
								Label(history, systemImage: "clock.arrow.circlepath")
									.searchCompletion(history)

								//TODO: delete keyword support on tvOS (longpress not work)
									.focusable(true)
									.highPriorityGesture(longPress)
									.onLongPressGesture(minimumDuration: 0.5, pressing: { _ in }) {
										print("press")
										self.showDeleteKeywordAlert.toggle()
									}
//									.simultaneousGesture(
//										LongPressGesture()
//											.onEnded { _ in
//										print("longpressed")
//										self.showDeleteKeywordAlert.toggle()
//									})

							}
							.alert(isPresented: $showDeleteKeywordAlert) {
								Alert(title: Text("Delete"), message: Text("Are you sure to delete this keyword?"),
									  primaryButton: .destructive(Text("Delete")) {
									searchHistory.removeAll { $0 == searchString }
									settingsHandler.setSearchHistory(history: searchHistory)
								}, secondaryButton: .cancel())
							}
#endif
						}
					}
                    .onSubmit(of: .search) {
						if searchString.lengthOfBytes(using: .utf8) > 0{
							print(searchString)
							if !searchHistory.contains(searchString) {
								searchHistory.insert(searchString, at: 0)
								settingsHandler.setSearchHistory(history: searchHistory)
								print("saved:\(searchHistory)")
							}
							listVC.getBGMList(funcType: selectedFunc, searchKeyword: searchString)
						}else{
                                listVC.getBGMList(funcType: selectedFunc, searchKeyword: "")
                            }
                        }

            }else{
				//for filtering items
                content
                    .searchable(text: $searchString, prompt: "Search...")
					.searchSuggestions {
						if searchString.isEmpty && searchHistory.count > 0{

#if !os(tvOS)
							Section("History") {
							ForEach(searchHistory, id: \.self) { history in
								Label(history, systemImage: "clock.arrow.circlepath")
									.searchCompletion(history)
										.swipeActions(edge: .trailing, allowsFullSwipe: true) {
											Button(role: .destructive) {
												searchHistory.removeAll { $0 == history }
												settingsHandler.setSearchHistory(history: searchHistory)
											} label: {
												Text("Delete")
											}
										}

								}
							}
#else
							ForEach(searchHistory, id: \.self) { history in
								Label(history, systemImage: "clock.arrow.circlepath")
									.searchCompletion(history)

									//TODO: delete keyword support on tvOS (longpress not work)
									.focusable(true)
									.highPriorityGesture(longPress)
									.onLongPressGesture(minimumDuration: 0.5, pressing: { _ in }) {
										print("press")
										self.showDeleteKeywordAlert.toggle()
									}
//									.simultaneousGesture(
//										LongPressGesture()
//											.onEnded { _ in
//										print("longpressed")
//										self.showDeleteKeywordAlert.toggle()
//									})

							}
							.alert(isPresented: $showDeleteKeywordAlert) {
								Alert(title: Text("Delete"), message: Text("Are you sure to delete this keyword?"),
									  primaryButton: .destructive(Text("Delete")) {
									searchHistory.removeAll { $0 == searchString }
									settingsHandler.setSearchHistory(history: searchHistory)
								}, secondaryButton: .cancel())
							}
#endif
						}
					}

					.onSubmit(of: .search){
						print("searchString:\(searchString)")
						if searchString.lengthOfBytes(using: .utf8) > 0{
							if !searchHistory.contains(searchString) {
								searchHistory.insert(searchString, at: 0)

								settingsHandler.setSearchHistory(history: searchHistory)
								print("saved:\(searchHistory)")
							}
						}
					}
            }
        case false:
            content
        }
    }

	var longPress: some Gesture {
		LongPressGesture(minimumDuration: 0.5)
			.onEnded { _ in
				print("longpress")
			}
	}
}

//struct BangumiListView_Previews: PreviewProvider {
//    static var previews: some View {
//        BangumiListView(animeArr: .constant([testBangumiItem1]), selectedItem: testBangumiItem1)
//    }
//}
