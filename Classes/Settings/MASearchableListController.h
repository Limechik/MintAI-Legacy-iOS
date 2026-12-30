#import "MAThemedTableViewController.h"

@interface MASearchableListController : MAThemedTableViewController
@property (nonatomic, copy, readonly) NSArray *visibleItems;
@property (nonatomic, strong, readonly) UISearchBar *searchBar;
- (void)configureItems:(NSArray *)items searchLabel:(NSString *)searchLabel;
- (NSString *)searchTextForItem:(id)item;
@end
