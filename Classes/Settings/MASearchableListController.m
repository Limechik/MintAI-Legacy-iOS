#import "MASearchableListController.h"
#import "MATheme.h"
#import "MALocalization.h"

@interface MASearchableListController () <UISearchBarDelegate>
@property (nonatomic, copy) NSArray *items;
@end

@implementation MASearchableListController

- (void)configureItems:(NSArray *)items searchLabel:(NSString *)searchLabel {
	self.items = items;
	_visibleItems = self.items;
	if (!searchLabel) return;
	_searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 44)];
	_searchBar.delegate = self;
	_searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	_searchBar.accessibilityLabel = searchLabel;
	_searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
	_searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
	[self installSearchHeader:_searchBar];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
	return self.visibleItems.count ? nil : MALocalizedString(@"Ничего не найдено");
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self installSearchHeader:self.searchBar];
}

- (void)viewWillDisappear:(BOOL)animated {
	[self.tableView.tableHeaderView endEditing:YES];
	[super viewWillDisappear:animated];
}

- (NSString *)searchTextForItem:(id)item {
	return [item description];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
	NSString *query = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	_visibleItems = self.items;
	if (query.length) {
		NSPredicate *matches = [NSPredicate predicateWithBlock:^BOOL(id item, NSDictionary *bindings) {
			return [[self searchTextForItem:item] rangeOfString:query
				options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound;
		}];
		_visibleItems = [self.items filteredArrayUsingPredicate:matches];
	}
	[self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
	[searchBar resignFirstResponder];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
	[self.tableView.tableHeaderView endEditing:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
	return self.visibleItems.count;
}

@end
